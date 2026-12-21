import AppKit
import FoxCore
import ServiceManagement

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        // Hidden choices: `defaults write io.github.chdominguez.gladisfox style flame` / `pixelSize 3`.
        if let st = UserDefaults.standard.string(forKey: "style"), let s = FoxStyle(rawValue: st) { FoxArt.style = s }
        let px = UserDefaults.standard.integer(forKey: "pixelSize")
        if (2...4).contains(px) { FoxArt.pixelSize = px }
        let controller = AppController()
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(controller) { app.run() }
    }
}

extension CGFloat {
    func clamped(_ lo: CGFloat, _ hi: CGFloat, default def: CGFloat) -> CGFloat { self <= 0 ? def : Swift.min(Swift.max(self, lo), hi) }
}

final class Settings {
    let d = UserDefaults.standard
    init() {
        d.register(defaults: ["name": "Kit", "mischief": false, "sounds": true, "quietEnabled": true, "quietStart": 23, "quietEnd": 8])
    }
    var name: String { d.string(forKey: "name") ?? "Kit" }
    var mischief: Bool { get { d.bool(forKey: "mischief") } set { d.set(newValue, forKey: "mischief") } }
    var sounds: Bool { get { d.bool(forKey: "sounds") } set { d.set(newValue, forKey: "sounds") } }
    var quietEnabled: Bool { get { d.bool(forKey: "quietEnabled") } set { d.set(newValue, forKey: "quietEnabled") } }
    var quietStart: Int { d.integer(forKey: "quietStart") }
    var quietEnd: Int { d.integer(forKey: "quietEnd") }
    var quietNow: Bool {
        guard quietEnabled else { return false }
        let h = Calendar.current.component(.hour, from: Date())
        let s = quietStart, e = quietEnd
        return s <= e ? (h >= s && h < e) : (h >= s || h < e)
    }
}

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static var scale: CGFloat { CGFloat(FoxArt.pixelSize) }  // points per canvas pixel

    let settings = Settings()
    var fox: Fox!
    var world = World(screens: [], windows: [])

    let foxPanel = SpritePanel(size: CGSize(width: CGFloat(FoxArt.canvasW) * scale, height: CGFloat(FoxArt.canvasH) * scale), level: .floating)
    let foxView = SpriteView(frame: CGRect(x: 0, y: 0, width: CGFloat(FoxArt.canvasW) * scale, height: CGFloat(FoxArt.canvasH) * scale))
    let denPanel = SpritePanel(size: CGSize(width: CGFloat(FoxArt.denW) * 2, height: CGFloat(FoxArt.denH) * 2),
                               level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1))
    let denView = SpriteView(frame: CGRect(x: 0, y: 0, width: CGFloat(FoxArt.denW) * 2, height: CGFloat(FoxArt.denH) * 2))
    let bubble = BubblePanel()
    var statusItem: NSStatusItem!
    let server = ControlServer()
    var timer: Timer?

    var mailbox: [String] = []
    var lastTick = CACurrentMediaTime()
    var frameCount = 0
    var lastMouse = NSEvent.mouseLocation
    var mouseVel = CGVector.zero
    var pressed = false
    var pressPoint = CGPoint.zero
    var userIdle = 0.0

    // MARK: Launch

    func applicationDidFinishLaunching(_ note: Notification) {
        foxPanel.contentView = foxView
        denPanel.contentView = denView
        refreshWorld()
        layoutDen()
        let home = homePoint
        fox = Fox(at: CGPoint(x: home.x, y: home.y + 300))
        fox.homeScreen = 0
        fox.homeX = home.x
        fox.mischief = settings.mischief
        denPanel.orderFrontRegardless()
        foxPanel.orderFrontRegardless()
        setupMouse()
        setupStatusItem()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshWorld(); self?.layoutDen()
        }
        server.onRequest = { [weak self] req, client in self?.handle(req, client: client) }
        do { try server.start() } catch { NSLog("GladisFox: control socket failed: \(error)") }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func applicationWillTerminate(_ note: Notification) { unlink(server.path) }

    var homePoint: CGPoint {
        CGPoint(x: denPanel.frame.minX + FoxArt.denBed.x * 2, y: world.screens.first?.frame.minY ?? 0)
    }

    func layoutDen() {
        guard let s = world.screens.first else { return }
        denPanel.setFrameOrigin(CGPoint(x: s.frame.minX + 16, y: s.frame.minY))
        if let fox { fox.homeX = homePoint.x }
    }

    // MARK: World

    func refreshWorld() {
        let primaryH = NSScreen.screens.first?.frame.height ?? 0
        let dock = dockInfo(primaryH: primaryH)
        let screens = NSScreen.screens.map { s -> ScreenInfo in
            var info = ScreenInfo(frame: s.frame, visible: s.visibleFrame)
            if let dock, dock.screen.intersects(s.frame.insetBy(dx: 2, dy: 2)) {
                info.dock = (s.frame.midX - dock.width / 2)...(s.frame.midX + dock.width / 2)
            }
            return info
        }
        let me = ProcessInfo.processInfo.processIdentifier
        var wins: [WindowInfo] = []
        if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            for w in list {
                guard (w[kCGWindowLayer as String] as? Int) == 0,
                      let pid = w[kCGWindowOwnerPID as String] as? Int32, pid != me,
                      (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                      let bd = w[kCGWindowBounds as String] as? NSDictionary,
                      let b = CGRect(dictionaryRepresentation: bd as CFDictionary),
                      let id = w[kCGWindowNumber as String] as? UInt32 else { continue }
                let frame = CGRect(x: b.minX, y: primaryH - b.maxY, width: b.width, height: b.height)
                wins.append(WindowInfo(id: id, frame: frame, owner: w[kCGWindowOwnerName as String] as? String ?? "", pid: pid))
            }
        }
        world = World(screens: screens, windows: wins)
    }

    // MARK: Dock

    var dockTiles = 0
    var dockTilesAt = -100.0

    /// The Dock when it is showing: which screen it is on and how wide it is. macOS reports the
    /// Dock as one screen-sized window that is on screen only while the Dock is visible, but not
    /// its width, so the width is estimated from its icon count and size.
    func dockInfo(primaryH: CGFloat) -> (screen: CGRect, width: CGFloat)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]],
              let w = list.first(where: { ($0[kCGWindowOwnerName as String] as? String) == "Dock" && ($0[kCGWindowLayer as String] as? Int) == 20 }),
              let bd = w[kCGWindowBounds as String] as? NSDictionary,
              let b = CGRect(dictionaryRepresentation: bd as CFDictionary) else { return nil }
        let d = UserDefaults(suiteName: "com.apple.dock")
        guard (d?.string(forKey: "orientation") ?? "bottom") == "bottom" else { return nil }
        let now = CACurrentMediaTime()
        if now - dockTilesAt > 5 {
            dockTilesAt = now
            let pinned = (d?.array(forKey: "persistent-apps") as? [[String: Any]] ?? [])
                .compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
            var ids = Set(pinned); ids.insert("com.apple.finder")
            for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular { if let id = a.bundleIdentifier { ids.insert(id) } }
            let others = (d?.array(forKey: "persistent-others") as? [Any])?.count ?? 0
            let recents = (d?.object(forKey: "show-recents") as? Bool ?? true) ? 3 : 0
            dockTiles = ids.count + others + recents + 1  // + Trash
        }
        let tile = CGFloat(d?.integer(forKey: "tilesize") ?? 0).clamped(16, 128, default: 48)
        let width = CGFloat(dockTiles) * tile * 1.08 + 40
        let frame = CGRect(x: b.minX, y: primaryH - b.maxY, width: b.width, height: b.height)
        return (frame, width)
    }

    // MARK: Frame loop

    func tick() {
        let now = CACurrentMediaTime()
        let dt = now - lastTick
        lastTick = now
        frameCount += 1
        if frameCount % 2 == 0 { refreshWorld() }

        let m = NSEvent.mouseLocation
        let inst = CGVector(dx: (m.x - lastMouse.x) / CGFloat(max(dt, 0.001)), dy: (m.y - lastMouse.y) / CGFloat(max(dt, 0.001)))
        mouseVel = CGVector(dx: mouseVel.dx * 0.6 + inst.dx * 0.4, dy: mouseVel.dy * 0.6 + inst.dy * 0.4)
        lastMouse = m
        if frameCount % 15 == 0 {
            userIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        }

        fox.mischief = settings.mischief
        fox.tick(Inputs(now: now, dt: dt, cursor: m, cursorVel: mouseVel, userIdle: userIdle, quiet: settings.quietNow,
                        buttonDown: NSEvent.pressedMouseButtons != 0 && !pressed), world: world)
        tickJobs(now)

        // Draw
        let sprite = FoxArt.sprite(fox.pose)
        foxView.sprite = sprite
        let anchor = fox.motion == .hang ? FoxArt.gripAnchor : FoxArt.feetAnchor
        let o = CGPoint(x: ((fox.pos.x - anchor.x * Self.scale) * 2).rounded() / 2, y: ((fox.pos.y - anchor.y * Self.scale) * 2).rounded() / 2)
        if foxPanel.frame.origin != o { foxPanel.setFrameOrigin(o) }

        // Inside her den she belongs to the desktop, so windows cover her like they cover the den.
        let homeLevel = NSWindow.Level(rawValue: denPanel.level.rawValue + 1)
        let wantLevel: NSWindow.Level = fox.atHome && (fox.activity == .sleep || fox.activity == .nap) && current == nil ? homeLevel : .floating
        if foxPanel.level != wantLevel { foxPanel.level = wantLevel; foxPanel.orderFrontRegardless() }

        // Clicks only land on her opaque pixels.
        let local = CGPoint(x: m.x - foxPanel.frame.minX, y: m.y - foxPanel.frame.minY)
        let onFox = foxView.hit(local)
        let wantIgnore = !(onFox || pressed)
        if foxPanel.ignoresMouseEvents != wantIgnore { foxPanel.ignoresMouseEvents = wantIgnore }
        let dl = CGPoint(x: m.x - denPanel.frame.minX, y: m.y - denPanel.frame.minY)
        let denIgnore = !denView.hit(dl)
        if denPanel.ignoresMouseEvents != denIgnore { denPanel.ignoresMouseEvents = denIgnore }

        // Mischief: she carries the cursor for a moment after pouncing on it.
        if let c = fox.cursorCarry, !pressed, let h = NSScreen.screens.first?.frame.height {
            CGWarpMouseCursorPosition(CGPoint(x: c.x, y: h - c.y))
            CGAssociateMouseAndMouseCursorPosition(1)
        }

        if frameCount % 30 == 0 { updateDen() }
        if bubble.isVisible, let si = world.screens.indices.contains(world.nearestScreen(to: fox.pos)) ? world.nearestScreen(to: fox.pos) : nil {
            bubble.follow(head: fox.headPoint, screen: world.screens[si].visible)
        }
    }

    var denState: (Bool, Bool)?
    func updateDen() {
        let h = Calendar.current.component(.hour, from: Date())
        let lamp = h >= 18 || h < 8 || fox.activity == .sleep
        let st = (!mailbox.isEmpty, lamp)
        if denState?.0 != st.0 || denState?.1 != st.1 || denView.sprite == nil {
            denState = st
            denView.sprite = FoxArt.den(flagUp: st.0, lampOn: st.1)
        }
    }

    // MARK: Mouse

    func setupMouse() {
        foxView.onMouseDown = { [weak self] e in
            guard let self else { return }
            if e.type == .rightMouseDown || e.clickCount == 2 { self.popMenu(e); return }
            self.pressed = true
            self.pressPoint = NSEvent.mouseLocation
        }
        foxView.onMouseDragged = { [weak self] _ in
            guard let self, self.pressed else { return }
            let m = NSEvent.mouseLocation
            if self.fox.motion != .held, hypot(m.x - self.pressPoint.x, m.y - self.pressPoint.y) > 4 {
                self.fox.grab(cursor: m)
                if self.current != nil, self.bubble.isVisible { self.bubble.orderOut(nil) }
            }
        }
        foxView.onMouseUp = { [weak self] _ in
            guard let self else { return }
            self.pressed = false
            if self.fox.motion == .held {
                self.fox.release(velocity: self.mouseVel)
                if self.current != nil, self.bubble.model.onAnswer != nil { self.bubble.orderFrontRegardless() }
            } else {
                self.fox.poke()
            }
        }
        denView.onMouseDown = { [weak self] e in
            guard let self else { return }
            let p = self.denView.convert(e.locationInWindow, from: nil)
            let px = CGPoint(x: p.x / 2, y: p.y / 2)
            if FoxArt.denMailbox.contains(px) { self.openMailbox() } else if self.fox.atHome { self.fox.wake() }
        }
    }

    func popMenu(_ e: NSEvent) {
        let menu = buildMenu()
        NSMenu.popUpContextMenu(menu, with: e, for: foxView)
    }

    // MARK: Menu bar

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let icon = FoxArt.headIcon()
        let img = NSImage(cgImage: icon.image, size: NSSize(width: CGFloat(icon.width) * 0.85, height: CGFloat(icon.height) * 0.85))
        statusItem.button?.image = img
        statusItem.button?.toolTip = "\(settings.name), Gladis's fox"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for item in buildMenu().items { item.menu?.removeItem(item); menu.addItem(item) }
    }

    func buildMenu() -> NSMenu {
        let m = NSMenu()
        let name = settings.name
        let head = NSMenuItem(title: "\(name) is \(fox.stateName)", action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        m.addItem(.separator())
        m.addItem(item("Call \(name) over", #selector(callOver)))
        m.addItem(item("Send \(name) home", #selector(sendHome)))
        m.addItem(item(fox.forcedSleep || fox.activity == .sleep ? "Wake up" : "Go to sleep", #selector(toggleSleep)))
        if !mailbox.isEmpty { m.addItem(item("Read mailbox (\(mailbox.count))", #selector(openMailbox))) }
        m.addItem(.separator())
        m.addItem(item("Mischief mode", #selector(toggleMischief), on: settings.mischief))
        m.addItem(item("Sounds", #selector(toggleSounds), on: settings.sounds))
        m.addItem(item(String(format: "Quiet hours (%02d:00–%02d:00)", settings.quietStart, settings.quietEnd), #selector(toggleQuiet), on: settings.quietEnabled))
        m.addItem(item("Open at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        m.addItem(.separator())
        m.addItem(item("Quit", #selector(quit)))
        return m
    }

    func item(_ title: String, _ sel: Selector, on: Bool? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        if let on { i.state = on ? .on : .off }
        return i
    }

    @objc func callOver() { enqueue(FoxRequest(cmd: "come"), client: nil) }
    @objc func sendHome() { enqueue(FoxRequest(cmd: "home"), client: nil) }
    @objc func toggleSleep() {
        if fox.forcedSleep || fox.activity == .sleep { fox.wake() } else { fox.forcedSleep = true }
    }
    @objc func toggleMischief() { settings.mischief.toggle() }
    @objc func toggleSounds() { settings.sounds.toggle() }
    @objc func toggleQuiet() { settings.quietEnabled.toggle() }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { NSLog("GladisFox: login item: \(error)") }
    }
    @objc func quit() { NSApp.terminate(nil) }

    @objc func openMailbox() {
        guard !mailbox.isEmpty, current == nil else { return }
        let msgs = mailbox
        enqueue(FoxRequest(cmd: "mailbox", text: msgs.joined(separator: "\n\n")), client: nil)
        mailbox.removeAll()
        updateDen()
    }

    func play(_ name: String) {
        guard settings.sounds else { return }
        NSSound(named: NSSound.Name(name))?.play()
    }

    // MARK: Jobs from Gladis

    final class Job {
        let req: FoxRequest
        let client: ControlServer.Client?
        var phase = Phase.queued
        var phaseT = 0.0
        var lingerUntil = 0.0
        var replied = false
        init(req: FoxRequest, client: ControlServer.Client?) { self.req = req; self.client = client }
        enum Phase { case queued, travel, showing, waitingUser, linger }
        func reply(_ r: FoxResponse) {
            guard !replied else { return }
            replied = true
            client?.reply(r)
        }
    }

    var queue: [Job] = []
    var current: Job?

    func handle(_ req: FoxRequest, client: ControlServer.Client) {
        switch req.cmd {
        case "status":
            var r = FoxResponse(status: "ok")
            r.state = fox.stateName
            r.position = [Double(fox.pos.x.rounded()), Double(fox.pos.y.rounded())]
            r.screen = world.nearestScreen(to: fox.pos) + 1
            r.atHome = fox.atHome
            r.userIdleS = (userIdle * 10).rounded() / 10
            r.quiet = settings.quietNow
            r.mailbox = mailbox.count
            r.queue = queue.count + (current == nil ? 0 : 1)
            client.reply(r)
        case "cancel":
            for j in queue { j.reply(FoxResponse(status: "cancelled")) }
            queue.removeAll()
            if let c = current { c.reply(FoxResponse(status: "cancelled")); finish(c) }
            client.reply(FoxResponse(status: "ok"))
        case "sleep":
            fox.forcedSleep = true; client.reply(FoxResponse(status: "ok"))
        case "wake":
            fox.wake(); client.reply(FoxResponse(status: "ok"))
        case "say", "ask":
            guard let t = req.text, !t.isEmpty else { client.reply(.error("missing text")); return }
            enqueue(req, client: client)
        case "find-me", "goto", "home", "emote", "come":
            enqueue(req, client: client)
        default:
            client.reply(.error("unknown command \(req.cmd)"))
        }
    }

    func enqueue(_ req: FoxRequest, client: ControlServer.Client?) {
        let job = Job(req: req, client: client)
        client?.onClose = { [weak self, weak job] in
            guard let self, let job, !job.replied else { return }
            job.replied = true
            if self.current === job { self.finish(job) } else { self.queue.removeAll { $0 === job } }
        }
        queue.append(job)
    }

    func tickJobs(_ now: Double) {
        if current == nil, !queue.isEmpty {
            let j = queue.removeFirst()
            current = j
            start(j, now)
        }
        guard let j = current else { return }
        let timeout = j.req.timeout ?? defaultTimeout(j.req.cmd)
        switch j.phase {
        case .queued: break
        case .travel:
            if fox.arrived || now - j.phaseT > 20 { arrive(j, now) }
        case .showing:
            if now - j.phaseT > timeout {
                if j.req.cmd == "say" { mailbox.append(j.req.text ?? ""); updateDen() }
                j.reply(FoxResponse(status: "timeout"))
                finish(j)
            }
        case .waitingUser:
            if userIdle < 1.5 {
                play("Purr")
                fox.task = .cursor
                fox.setActivity(.wave, for: 2.5)
                fox.show(.heart, for: 2)
                var r = FoxResponse(status: "found"); r.waitedS = (now - j.phaseT).rounded()
                j.reply(r)
                j.phase = .linger; j.lingerUntil = now + 3
            } else if now - j.phaseT > timeout {
                j.reply(FoxResponse(status: "timeout"))
                finish(j)
            }
        case .linger:
            if fox.arrived, fox.activity != .wave, j.req.cmd == "find-me" { fox.setActivity(.wave, for: 2) }
            if now > j.lingerUntil { finish(j) }
        }
    }

    func defaultTimeout(_ cmd: String) -> Double {
        switch cmd {
        case "ask": 300
        case "say", "mailbox": 120
        case "find-me": 600
        default: 30
        }
    }

    func start(_ j: Job, _ now: Double) {
        j.phase = .travel; j.phaseT = now
        fox.wake()
        fox.forcedSleep = false
        switch j.req.cmd {
        case "say", "ask", "find-me", "come", "mailbox":
            fox.task = .cursor
            if j.req.cmd != "come" { fox.show(.exclaim, for: 1.2) }
        case "home":
            fox.task = .home
        case "emote":
            let e = j.req.emote ?? "wave"
            switch e {
            case "wave": fox.setActivity(.wave, for: 2.5)
            case "happy": fox.setActivity(.petted, for: 2.6)
            case "sleepy": fox.setActivity(.nap, for: 20)
            case "think": fox.show(.question, for: 2.5); fox.setActivity(.sit, for: 2.5)
            default:
                if let em = Emote(rawValue: e) { fox.show(em, for: 2.5); fox.setActivity(.sit, for: 2.5) }
                else { j.reply(.error("unknown emote \(e)")); finish(j); return }
            }
            j.reply(FoxResponse(status: "ok"))
            j.phase = .linger; j.lingerUntil = now + 2.5
        case "goto":
            if j.req.home == true { fox.task = .home; return }
            if let app = j.req.app?.lowercased() {
                let segs = world.windows.filter { $0.owner.lowercased().contains(app) }
                    .lazy.compactMap { w in self.world.segments(.window(w.id)).max { $0.width < $1.width } }.first
                guard let seg = segs else { j.reply(.error("no visible window for \(j.req.app ?? "")")); finish(j); return }
                fox.task = .place(seg.kind, (seg.x0 + seg.x1) / 2)
            } else if let n = j.req.screen {
                guard n >= 1, n <= world.screens.count else { j.reply(.error("no screen \(n), there are \(world.screens.count)")); finish(j); return }
                let s = world.screens[n - 1]
                let onDock = !world.segments(.dock(n - 1)).isEmpty
                fox.task = .place(onDock ? .dock(n - 1) : .floor(n - 1), s.frame.midX)
            } else {
                j.reply(.error("goto needs --app, --screen or --home")); finish(j)
            }
        default: break
        }
    }

    func arrive(_ j: Job, _ now: Double) {
        j.phase = .showing; j.phaseT = now
        let name = settings.name
        // Stay put where she is while talking.
        if let k = fox.support { fox.task = .place(k, fox.pos.x) }
        switch j.req.cmd {
        case "say", "mailbox":
            fox.setActivity(.read, for: .infinity)
            play("Pop")
            bubble.present(title: j.req.cmd == "mailbox" ? "\(name) · mailbox" : "\(name) · from Gladis", text: j.req.text ?? "", options: ["OK"], freeText: false) { [weak self] _ in
                guard let self else { return }
                j.reply(FoxResponse(status: "read"))
                self.fox.show(.heart, for: 1.5)
                self.finish(j)
            }
            if j.req.wait != true { j.reply(FoxResponse(status: "shown")) }
        case "ask":
            fox.setActivity(.read, for: .infinity)
            play("Pop")
            let opts = j.req.options ?? []
            bubble.present(title: "\(name) · Gladis asks", text: j.req.text ?? "", options: opts, freeText: j.req.freeText == true || opts.isEmpty) { [weak self] answer in
                guard let self else { return }
                var r = FoxResponse(status: "answered"); r.answer = answer
                j.reply(r)
                self.fox.show(.heart, for: 1.5)
                self.finish(j)
            }
        case "find-me":
            fox.setActivity(.wave, for: 2.5)
            if userIdle > 20 {
                j.phase = .waitingUser
                fox.setActivity(.waiting, for: .infinity)
            } else {
                play("Purr")
                var r = FoxResponse(status: "found"); r.waitedS = 0
                j.reply(r)
                j.phase = .linger; j.lingerUntil = now + 2.5
            }
        case "come":
            fox.setActivity(.wave, for: 2)
            j.phase = .linger; j.lingerUntil = now + 2
        default: // goto, home
            j.reply(FoxResponse(status: "arrived"))
            j.phase = .linger; j.lingerUntil = now + 0.5
        }
    }

    func finish(_ j: Job) {
        guard current === j else { queue.removeAll { $0 === j }; return }
        if j.phase == .showing || bubble.isVisible { bubble.dismiss() }
        current = nil
        fox.task = nil
        if fox.activity == .read || fox.activity == .waiting { fox.setActivity(.sit, for: 3) }
    }
}
