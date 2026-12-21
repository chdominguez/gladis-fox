import Darwin
import Foundation
import FoxCore

/// Unix socket server. Each connection sends one JSON request line and gets one JSON reply line.
/// If the client goes away before the reply (e.g. Gladis's ssh was killed), `onClose` fires so the job can be cancelled.
final class ControlServer {
    final class Client {
        let fd: Int32
        var buffer = Data()
        var source: DispatchSourceRead?
        var closed = false
        var gotRequest = false
        var onClose: (() -> Void)?
        init(fd: Int32) { self.fd = fd }

        func reply(_ r: FoxResponse) {
            guard !closed else { return }
            let data = FoxWire.line(r)
            data.withUnsafeBytes { raw in
                var off = 0
                while off < data.count {
                    let n = write(fd, raw.baseAddress! + off, data.count - off)
                    if n <= 0 { break }
                    off += n
                }
            }
            close()
        }

        func close() {
            guard !closed else { return }
            closed = true
            source?.cancel()
        }
    }

    let path: String
    var onRequest: ((FoxRequest, Client) -> Void)?
    private var listenFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private var clients: [ObjectIdentifier: Client] = [:]

    init(path: String = FoxWire.socketPath) { self.path = path }

    func start() throws {
        signal(SIGPIPE, SIG_IGN)
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        unlink(path)
        listenFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listenFD >= 0 else { throw NSError(domain: "fox", code: 1, userInfo: [NSLocalizedDescriptionKey: "socket() failed"]) }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { throw NSError(domain: "fox", code: 2, userInfo: [NSLocalizedDescriptionKey: "socket path too long"]) }
        withUnsafeMutableBytes(of: &addr.sun_path) { p in
            for (i, b) in bytes.enumerated() { p[i] = b }
            p[bytes.count] = 0
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let rc = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listenFD, $0, len) } }
        guard rc == 0 else { throw NSError(domain: "fox", code: 3, userInfo: [NSLocalizedDescriptionKey: "bind failed: \(String(cString: strerror(errno)))"]) }
        chmod(path, 0o600)
        listen(listenFD, 16)
        _ = fcntl(listenFD, F_SETFL, O_NONBLOCK)
        let src = DispatchSource.makeReadSource(fileDescriptor: listenFD, queue: .main)
        src.setEventHandler { [weak self] in self?.acceptAll() }
        src.resume()
        acceptSource = src
    }

    private func acceptAll() {
        while true {
            let fd = accept(listenFD, nil, nil)
            if fd < 0 { return }
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            var on: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            let c = Client(fd: fd)
            let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
            c.source = src
            let id = ObjectIdentifier(c)
            clients[id] = c
            src.setEventHandler { [weak self, weak c] in
                guard let self, let c else { return }
                self.read(c)
            }
            src.setCancelHandler { [weak self] in
                Darwin.close(fd)
                self?.clients[id] = nil
            }
            src.resume()
        }
    }

    private func read(_ c: Client) {
        var buf = [UInt8](repeating: 0, count: 8192)
        let n = Darwin.read(c.fd, &buf, buf.count)
        if n <= 0 {
            if n == 0 || (errno != EAGAIN && errno != EINTR) {
                let cb = c.onClose
                c.onClose = nil
                c.close()
                cb?()
            }
            return
        }
        guard !c.gotRequest else { return }
        c.buffer.append(contentsOf: buf[0..<n])
        if c.buffer.count > 256_000 { c.reply(.error("request too large")); return }
        guard let nl = c.buffer.firstIndex(of: 10) else { return }
        c.gotRequest = true
        let line = c.buffer[c.buffer.startIndex..<nl]
        guard let req = try? FoxWire.decoder().decode(FoxRequest.self, from: line) else { c.reply(.error("bad request")); return }
        onRequest?(req, c)
    }
}
