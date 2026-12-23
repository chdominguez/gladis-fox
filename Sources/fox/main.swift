import Darwin
import Foundation
import FoxCore

// fox: command the Gladis fox. Prints one JSON line. Exit 0 = ok, 3 = timeout, 2 = app not reachable, 1 = error.

let usage = """
usage: fox <command> [options]

  say TEXT [--wait] [--timeout S]       run to the user and show TEXT. Returns once shown
                                        ("shown"); with --wait, once read ("read") or timeout.
                                        Unread messages go to the den mailbox. Default timeout 120.
  ask TEXT [--options "A,B,..."] [--text] [--timeout S]
                                        ask the user; prints {"status":"answered","answer":...}.
                                        No options (or --text) shows a text field. Default timeout 300.
  find-me [--timeout S]                 go to the user and wave; if they are away, wait for them
                                        ({"status":"found","waited_s":N}). Default timeout 600.
  goto --app NAME | --screen N | --home go stand on a window of that app, a screen (1-based), or home
  home                                  go home
  emote wave|happy|sleepy|think|heart|music|question|exclaim
  sleep | wake                          put her (and her friend) to bed / wake them
  friend on|off                         invite or say bye to Sunny, the yellow fox who lives with her
  play [greet|chase|leapfrog|chat|walk|nap]
                                        the two foxes play together (random game if none given)
  farm [open [TAB]]                     the garden: plots, pantry, coins and how the foxes feel
                                        (open: also open its panel; TAB is today, garden, den,
                                        trips, shop, bag or album)
  plant CROP                            sow CROP in the first free plot (radish is always free)
  focus [MINUTES|stop]                  the foxes nap while the user works, then bring a reward
                                        (default 25)
  status                                where she is, what she's doing, user idle time, quiet hours
  cancel                                drop everything queued and close any bubble
"""

var args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first, !["-h", "--help", "help"].contains(cmd) else { print(usage); exit(args.isEmpty ? 1 : 0) }
args.removeFirst()

var req = FoxRequest(cmd: cmd)
var words: [String] = []
var i = 0
func value() -> String {
    i += 1
    guard i < args.count else { FileHandle.standardError.write(Data("fox: \(args[i - 1]) needs a value\n".utf8)); exit(1) }
    return args[i]
}
while i < args.count {
    let a = args[i]
    switch a {
    case "--timeout": req.timeout = Double(value())
    case "--wait": req.wait = true
    case "--text": req.freeText = true
    case "--options": req.options = value().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    case "--app": req.app = value()
    case "--screen": req.screen = Int(value())
    case "--home": req.home = true
    default: words.append(a)
    }
    i += 1
}
if !words.isEmpty {
    if cmd == "emote" { req.emote = words.joined(separator: " ") } else { req.text = words.joined(separator: " ") }
}
let known = ["say", "ask", "find-me", "goto", "home", "emote", "sleep", "wake", "status", "cancel", "come", "friend", "play", "farm", "plant", "focus"]
guard known.contains(cmd) else { FileHandle.standardError.write(Data("fox: unknown command \(cmd)\n\n\(usage)\n".utf8)); exit(1) }

func connectSocket() -> Int32? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(FoxWire.socketPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { p in
        for (k, b) in bytes.enumerated() where k < p.count - 1 { p[k] = b }
    }
    let rc = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    if rc != 0 { close(fd); return nil }
    var on: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    return fd
}

var fd = connectSocket()
if fd == nil {
    // Start the app (works over SSH too, as long as you're logged in at the Mac) and retry.
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    p.arguments = ["-g", "-a", "GladisFox"]
    try? p.run(); p.waitUntilExit()
    for _ in 0..<40 where fd == nil { usleep(250_000); fd = connectSocket() }
}
guard let fd else {
    print(String(decoding: FoxWire.line(FoxResponse.error("GladisFox is not running and could not be started")), as: UTF8.self), terminator: "")
    exit(2)
}

let out = FoxWire.line(req)
_ = out.withUnsafeBytes { write(fd, $0.baseAddress, out.count) }

var buf = Data()
var chunk = [UInt8](repeating: 0, count: 4096)
while true {
    let n = read(fd, &chunk, chunk.count)
    if n <= 0 { break }
    buf.append(contentsOf: chunk[0..<n])
    if buf.contains(10) { break }
}
close(fd)
guard let nl = buf.firstIndex(of: 10), let resp = try? FoxWire.decoder().decode(FoxResponse.self, from: buf[..<nl]) else {
    print(String(decoding: FoxWire.line(FoxResponse.error("no reply from GladisFox")), as: UTF8.self), terminator: "")
    exit(1)
}
print(String(decoding: FoxWire.line(resp), as: UTF8.self), terminator: "")
exit(resp.ok ? 0 : (resp.status == "timeout" ? 3 : 1))
