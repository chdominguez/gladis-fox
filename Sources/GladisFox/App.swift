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
        d.register(defaults: ["name": "Kit", "mischief": false, "sounds": true, "quietEnabled": true, "quietStart": 23, "quietEnd": 8,
                              "friend": false, "friendName": "Sunny", "garden": true, "farmSpeed": 1.0, "southern": false])
    }
    var name: String { d.string(forKey: "name") ?? "Kit" }
    var friendName: String { d.string(forKey: "friendName") ?? "Sunny" }
    var friend: Bool { get { d.bool(forKey: "friend") } set { d.set(newValue, forKey: "friend") } }
    var garden: Bool { get { d.bool(forKey: "garden") } set { d.set(newValue, forKey: "garden") } }
    /// Hidden: make the garden's clock run faster (development), and southern-hemisphere seasons.
    var farmSpeed: Double { max(1, d.double(forKey: "farmSpeed")) }
    var southern: Bool { d.bool(forKey: "southern") }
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

/// One fox on screen: her brain plus her little window.
final class FoxBody {
    let fox: Fox
    let panel: SpritePanel
    let view: SpriteView
    var pressed = false
    var pressPoint = CGPoint.zero
    init(_ fox: Fox) {
        self.fox = fox
        let size = CGSize(width: CGFloat(FoxArt.canvasW) * AppController.scale, height: CGFloat(FoxArt.canvasH) * AppController.scale)
        panel = SpritePanel(size: size, level: .floating)
        view = SpriteView(frame: CGRect(origin: .zero, size: size))
        panel.contentView = view
    }
}

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static var scale: CGFloat { CGFloat(FoxArt.pixelSize) }  // points per canvas pixel
    /// With a friend over, the two beds in the den (relative to the den's bed spot): nose to nose, tails out.
    static let kitBedShift: CGFloat = 22, friendBedOffset: CGFloat = -46

    let settings = Settings()
    var kit: FoxBody!
    var fox: Fox { kit.fox }
    var friend: FoxBody?
    var duo: Duo?
    /// The foxes on screen: everyone except the one on a trip.
    var bodies: [FoxBody] { ([kit] + (friend.map { [$0] } ?? [])).filter { $0 !== awayBody } }
    var awayBody: FoxBody?
    var anyPressed: Bool { bodies.contains { $0.pressed } }
    var world = World(screens: [], windows: [])
    let denPanel = SpritePanel(size: CGSize(width: CGFloat(FoxArt.denW) * 2, height: CGFloat(FoxArt.denH) * 2),
                               level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1))
    let denView = SpriteView(frame: CGRect(x: 0, y: 0, width: CGFloat(FoxArt.denW) * 2, height: CGFloat(FoxArt.denH) * 2))
    let bubble = BubblePanel()
    private(set) lazy var farm = FarmController(self)
    var statusItem: NSStatusItem!
    let server = ControlServer()
    var timer: Timer?

    var mailbox: [String] = []
    var lastTick = CACurrentMediaTime()
    var frameCount = 0
    var lastMouse = NSEvent.mouseLocation
    var mouseVel = CGVector.zero
    var userIdle = 0.0

    // MARK: Launch

    func applicationDidFinishLaunching(_ note: Notification) {
        denPanel.contentView = denView
        refreshWorld()
        layoutDen()
        let home = homePoint
        kit = FoxBody(Fox(at: CGPoint(x: home.x, y: home.y + 300)))
        fox.homeScreen = 0
        fox.homeX = home.x
        fox.mischief = settings.mischief
        denPanel.orderFrontRegardless()
        kit.panel.orderFrontRegardless()
        setupMouse(kit)
        setupDenMouse()
        if settings.friend { setFriend(true, greet: false) }
        farm.start()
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

    func applicationWillTerminate(_ note: Notification) { farm.save(); unlink(server.path) }

    var homePoint: CGPoint {
        CGPoint(x: denPanel.frame.minX + FoxArt.denBed.x * 2, y: world.screens.first?.frame.minY ?? 0)
    }

    func layoutDen() {
        guard let s = world.screens.first else { return }
        let size = CGSize(width: CGFloat(FoxArt.denW) * 2, height: CGFloat(FoxArt.denHeight(farm.state.den)) * 2)
        denPanel.setFrame(CGRect(origin: CGPoint(x: s.frame.minX + 16, y: s.frame.minY), size: size), display: true)
        denView.frame = CGRect(origin: .zero, size: size)
        if let kit { kit.fox.homeX = homePoint.x + (friend == nil ? 0 : Self.kitBedShift) }
        friend?.fox.homeX = homePoint.x + Self.friendBedOffset
    }

    // MARK: Friend

    func setFriend(_ on: Bool, greet: Bool = true) {
        settings.friend = on
        if on, friend == nil {
            let home = homePoint
            let f = Fox(at: CGPoint(x: home.x + Self.friendBedOffset, y: home.y + 300), coat: .yellow)
            f.homeScreen = 0
            f.homeX = home.x + Self.friendBedOffset
            let body = FoxBody(f)
            friend = body
            setupMouse(body)
            body.panel.orderFrontRegardless()
            duo = Duo(kit.fox, f)
            duo?.onFinish = { [weak self] in self?.farm.played($0) }
            layoutDen()
            if greet { duo?.play(.greet) }
        } else if !on, let body = friend {
            duo?.stop()
            duo = nil
            body.panel.orderOut(nil)
            if awayBody === body { awayBody = nil }
            friend = nil
            layoutDen()
        }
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
        let inp = Inputs(now: now, dt: dt, cursor: m, cursorVel: mouseVel, userIdle: userIdle, quiet: settings.quietNow || farm.focusing,
                         buttonDown: NSEvent.pressedMouseButtons != 0 && !anyPressed)
        if awayBody == nil { duo?.update(inp, world: world) }
        farm.tick(inp)
        for b in bodies { b.fox.tick(inp, world: world) }
        tickJobs(now)

        for b in bodies { draw(b, mouse: m) }
        let dl = CGPoint(x: m.x - denPanel.frame.minX, y: m.y - denPanel.frame.minY)
        let denIgnore = !denView.hit(dl)
        if denPanel.ignoresMouseEvents != denIgnore { denPanel.ignoresMouseEvents = denIgnore }

        // Mischief: she carries the cursor for a moment after pouncing on it.
        if let c = fox.cursorCarry, awayBody !== kit, !anyPressed, let h = NSScreen.screens.first?.frame.height {
            CGWarpMouseCursorPosition(CGPoint(x: c.x, y: h - c.y))
            CGAssociateMouseAndMouseCursorPosition(1)
        }

        if frameCount % 30 == 0 { updateDen() }
        if bubble.isVisible, let si = world.screens.indices.contains(world.nearestScreen(to: fox.pos)) ? world.nearestScreen(to: fox.pos) : nil {
            bubble.follow(head: fox.headPoint, screen: world.screens[si].visible)
        }
    }

    func draw(_ b: FoxBody, mouse m: CGPoint) {
        let f = b.fox
        b.view.sprite = FoxArt.sprite(f.pose)
        let anchor = f.motion == .hang ? FoxArt.gripAnchor : FoxArt.feetAnchor
        let o = CGPoint(x: ((f.pos.x - anchor.x * Self.scale) * 2).rounded() / 2, y: ((f.pos.y - anchor.y * Self.scale) * 2).rounded() / 2)
        if b.panel.frame.origin != o { b.panel.setFrameOrigin(o) }

        // Inside her den she belongs to the desktop, so windows cover her like they cover the den.
        let homeLevel = NSWindow.Level(rawValue: denPanel.level.rawValue + 1)
        let busy = b === kit && current != nil
        let wantLevel: NSWindow.Level = f.atHome && (f.activity == .sleep || f.activity == .nap) && !busy ? homeLevel : .floating
        if b.panel.level != wantLevel { b.panel.level = wantLevel; b.panel.orderFrontRegardless() }

        // Clicks only land on her opaque pixels.
        let local = CGPoint(x: m.x - b.panel.frame.minX, y: m.y - b.panel.frame.minY)
        let wantIgnore = !(b.view.hit(local) || b.pressed)
        if b.panel.ignoresMouseEvents != wantIgnore { b.panel.ignoresMouseEvents = wantIgnore }
    }

    var denScene: DenScene?
    func updateDen() {
        let h = Calendar.current.component(.hour, from: Date())
        let lamp = h >= 18 || h < 8 || bodies.contains { $0.fox.activity == .sleep }
        let st = DenScene(tier: farm.state.den, placed: farm.state.placed, flagUp: !mailbox.isEmpty || farm.hasPost, lampOn: lamp)
        guard st != denScene else { return }
        if st.tier != denScene?.tier { layoutDen() }
        denScene = st
        denView.sprite = FoxArt.den(st)
    }

    // MARK: Mouse

    func setupMouse(_ b: FoxBody) {
        let isKit = b === kit
        b.view.onMouseDown = { [weak self, weak b] e in
            guard let self, let b else { return }
            if e.type == .rightMouseDown || e.clickCount == 2 { self.popMenu(e, on: b.view); return }
            b.pressed = true
            b.pressPoint = NSEvent.mouseLocation
        }
        b.view.onMouseDragged = { [weak self, weak b] _ in
            guard let self, let b, b.pressed else { return }
            let m = NSEvent.mouseLocation
            if b.fox.motion != .held, hypot(m.x - b.pressPoint.x, m.y - b.pressPoint.y) > 4 {
                b.fox.grab(cursor: m)
                if isKit, self.current != nil, self.bubble.isVisible { self.bubble.orderOut(nil) }
            }
        }
        b.view.onMouseUp = { [weak self, weak b] _ in
            guard let self, let b else { return }
            b.pressed = false
            if b.fox.motion == .held {
                b.fox.release(velocity: self.mouseVel)
                if isKit, self.current != nil, self.bubble.model.onAnswer != nil { self.bubble.orderFrontRegardless() }
            } else {
                b.fox.poke()
            }
        }
    }

    func setupDenMouse() {
        denView.onMouseDown = { [weak self] e in
            guard let self else { return }
            let p = self.denView.convert(e.locationInWindow, from: nil)
            let px = CGPoint(x: p.x / 2, y: p.y / 2)
            let home = self.bodies.filter { $0.fox.atHome }
            if FoxArt.denMailbox.contains(px) { self.openMailbox() }
            else if home.isEmpty || px.y > 31, self.settings.garden { self.farm.open(.den) }
            else { for b in home { b.fox.wake() } }
        }
    }

    func popMenu(_ e: NSEvent, on view: NSView) {
        NSMenu.popUpContextMenu(buildMenu(), with: e, for: view)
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
        func doing(_ b: FoxBody) -> String { b === awayBody ? "on a trip" : b.fox.stateName }
        var status = "\(name) is \(doing(kit))"
        if let f = friend { status += " · \(settings.friendName) is \(doing(f))" }
        let head = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        m.addItem(.separator())
        m.addItem(item("Call \(name) over", #selector(callOver), icon: FoxArt.callIcon))
        m.addItem(item("Send \(name) home", #selector(sendHome), icon: FoxArt.denIcon))
        m.addItem(item(fox.forcedSleep || fox.activity == .sleep ? "Wake up" : "Go to sleep", #selector(toggleSleep), icon: FoxArt.moonIcon))
        if !mailbox.isEmpty { m.addItem(item("Read mailbox (\(mailbox.count))", #selector(openMailbox), icon: FoxArt.mailIcon)) }
        m.addItem(.separator())
        m.addItem(item("\(settings.friendName), the yellow fox", #selector(toggleFriend), on: friend != nil, icon: FoxArt.headIcon(.yellow)))
        if friend != nil {
            let play = NSMenuItem(title: "Play together", action: nil, keyEquivalent: "")
            play.image = Self.menuImage(FoxArt.ballIcon)
            let sub = NSMenu()
            let titles: [Duo.Game: String] = [.greet: "Say hi", .chase: "Play tag", .leapfrog: "Leapfrog", .chat: "Have a chat",
                                              .walk: "Go for a walk", .nap: "Nap together"]
            for g in Duo.Game.allCases {
                let it = item(titles[g] ?? g.rawValue, #selector(playGame(_:)), on: duo?.game == g)
                it.representedObject = g.rawValue
                sub.addItem(it)
            }
            play.submenu = sub
            m.addItem(play)
        }
        m.addItem(.separator())
        if settings.garden {
            for (t, title) in [(FarmModel.Tab.today, "Today's wishes"), (.garden, "Garden"), (.den, "Den"), (.trips, "Trips"), (.shop, "Shop"), (.bag, "Bag"), (.album, "Album")] {
                let it = item(title, #selector(openTab(_:)), icon: t.icon)
                it.representedObject = t.rawValue
                m.addItem(it)
            }
            if let g = farm.state.snack { m.addItem(item("Give \(name) a \(g.rawValue)", #selector(giveTreat), icon: FoxArt.icon(g))) }
            m.addItem(.separator())
            if let f = farm.state.focus {
                m.addItem(item("Stop focusing (\(FarmView.time(f.remaining(Date()))) left)", #selector(stopFocus), icon: FoxArt.focusIcon))
            } else {
                let focus = NSMenuItem(title: "Focus together", action: nil, keyEquivalent: "")
                focus.image = Self.menuImage(FoxArt.focusIcon)
                let sub = NSMenu()
                for n in FocusSession.lengths { let it = item("\(n) minutes", #selector(startFocus(_:)), icon: FoxArt.clockIcon); it.representedObject = n; sub.addItem(it) }
                focus.submenu = sub
                m.addItem(focus)
            }
            m.addItem(.separator())
        }
        m.addItem(item("Show the garden", #selector(toggleGarden), on: settings.garden))
        m.addItem(.separator())
        m.addItem(item("Mischief mode", #selector(toggleMischief), on: settings.mischief))
        m.addItem(item("Sounds", #selector(toggleSounds), on: settings.sounds))
        m.addItem(item(String(format: "Quiet hours (%02d:00–%02d:00)", settings.quietStart, settings.quietEnd), #selector(toggleQuiet), on: settings.quietEnabled))
        m.addItem(item("Open at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        m.addItem(.separator())
        m.addItem(item("Quit", #selector(quit)))
        return m
    }

    static func menuImage(_ s: Sprite) -> NSImage {
        let k = 16 / CGFloat(max(s.width, s.height))
        return NSImage(size: NSSize(width: 16, height: 16), flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.interpolationQuality = .none
            let w = CGFloat(s.width) * k, h = CGFloat(s.height) * k
            c.draw(s.image, in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
            return true
        }
    }

    func item(_ title: String, _ sel: Selector, on: Bool? = nil, icon: Sprite? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        if let on { i.state = on ? .on : .off }
        if let icon { i.image = Self.menuImage(icon) }
        return i
    }

    @objc func callOver() { enqueue(FoxRequest(cmd: "come"), client: nil) }
    @objc func sendHome() { enqueue(FoxRequest(cmd: "home"), client: nil) }
    @objc func toggleSleep() {
        if fox.forcedSleep || fox.activity == .sleep { for b in bodies { b.fox.wake() } } else { for b in bodies { b.fox.forcedSleep = true } }
    }
    @objc func toggleFriend() { setFriend(friend == nil) }
    @objc func playGame(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let g = Duo.Game(rawValue: raw) else { return }
        startGame(g)
    }

    /// Wakes them and starts a game. Returns an error message if they can't play right now.
    @discardableResult
    func startGame(_ g: Duo.Game?) -> String? {
        guard let duo else { return "no friend: run `fox friend on` first" }
        if settings.quietNow { return "quiet hours: they're asleep" }
        if farm.focusing { return "it's focus time" }
        if awayBody != nil { return "one of them is on a trip" }
        if current != nil { return "\(settings.name) is busy with a message" }
        for b in bodies { b.fox.wake() }
        duo.play(g)
        return nil
    }
    @objc func openTab(_ sender: NSMenuItem) {
        if let t = (sender.representedObject as? String).flatMap(FarmModel.Tab.init(rawValue:)) { farm.open(t) }
    }
    @objc func startFocus(_ sender: NSMenuItem) { if let n = sender.representedObject as? Int { farm.change { try $0.startFocus(minutes: n) } } }
    @objc func stopFocus() { farm.change { $0.stopFocus() } }
    @objc func giveTreat() { if let g = farm.state.snack { farm.feed(g, friend: false) } }
    @objc func toggleGarden() { settings.garden.toggle(); farm.apply() }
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
        if mailbox.isEmpty, farm.hasPost { farm.open(.album); return }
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
            r.state = awayBody === kit ? "travelling" : fox.stateName
            r.position = [Double(fox.pos.x.rounded()), Double(fox.pos.y.rounded())]
            r.screen = world.nearestScreen(to: fox.pos) + 1
            r.atHome = fox.atHome && awayBody !== kit
            r.userIdleS = (userIdle * 10).rounded() / 10
            r.quiet = settings.quietNow || farm.focusing
            r.mailbox = mailbox.count
            r.queue = queue.count + (current == nil ? 0 : 1)
            r.friend = friend.map { $0 === awayBody ? "travelling" : $0.fox.stateName }
            r.game = duo?.game?.rawValue
            client.reply(r)
        case "friend":
            switch req.text?.lowercased() {
            case "on", "yes", "true": setFriend(true)
            case "off", "no", "false": setFriend(false)
            case nil, "": break
            default: client.reply(.error("usage: fox friend on|off")); return
            }
            var r = FoxResponse(status: "ok"); r.friend = friend?.fox.stateName ?? "off"
            client.reply(r)
        case "play":
            var g: Duo.Game?
            if let t = req.text?.lowercased(), !t.isEmpty, t != "any" {
                guard let gg = Duo.Game(rawValue: t) else {
                    client.reply(.error("unknown game \(t); one of \(Duo.Game.allCases.map(\.rawValue).joined(separator: ", "))")); return
                }
                g = gg
            }
            if let err = startGame(g) { client.reply(.error(err)) } else { client.reply(FoxResponse(status: "ok")) }
        case "farm", "plant", "focus":
            guard settings.garden else { client.reply(.error("the garden is hidden (turn it on in the menu)")); return }
            if req.cmd == "plant" {
                guard let c = req.text.flatMap({ Crop(rawValue: $0.lowercased()) }) else {
                    client.reply(.error("usage: fox plant \(Crop.allCases.map(\.rawValue).joined(separator: "|"))")); return
                }
                if let e = farm.change({ try $0.plant(c) }) { client.reply(.error(e)); return }
            }
            if req.cmd == "focus" {
                let t = req.text?.lowercased() ?? "25"
                if t == "stop" { farm.change { $0.stopFocus() } }
                else if let n = Int(t) { if let e = farm.change({ try $0.startFocus(minutes: n) }) { client.reply(.error(e)); return } }
                else { client.reply(.error("usage: fox focus [MINUTES|stop]")); return }
            }
            if req.cmd == "farm", let w = req.text?.lowercased().split(separator: " "), w.first == "open" {
                let t = w.count > 1 ? FarmModel.Tab(rawValue: String(w[1])) : .garden
                guard let t else { client.reply(.error("no tab \(w[1])")); return }
                farm.open(t)
            }
            var r = FoxResponse(status: "ok"); r.farm = farm.report
            client.reply(r)
        case "cancel":
            for j in queue { j.reply(FoxResponse(status: "cancelled")) }
            queue.removeAll()
            if let c = current { c.reply(FoxResponse(status: "cancelled")); finish(c) }
            client.reply(FoxResponse(status: "ok"))
        case "sleep":
            for b in bodies { b.fox.forcedSleep = true }; client.reply(FoxResponse(status: "ok"))
        case "wake":
            for b in bodies { b.fox.wake() }; client.reply(FoxResponse(status: "ok"))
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
        case "focus-done": 60
        default: 30
        }
    }

    func start(_ j: Job, _ now: Double) {
        j.phase = .travel; j.phaseT = now
        fox.wake()
        fox.forcedSleep = false
        switch j.req.cmd {
        case "say", "ask", "find-me", "come", "mailbox", "focus-done":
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
        case "say", "mailbox", "focus-done":
            fox.setActivity(.read, for: .infinity)
            play(j.req.cmd == "focus-done" ? "Glass" : "Pop")
            bubble.present(title: j.req.cmd == "mailbox" ? "\(name) · mailbox" : j.req.cmd == "focus-done" ? "\(name) · focus time" : "\(name) · from Gladis", text: j.req.text ?? "", options: ["OK"], freeText: false) { [weak self] _ in
                guard let self else { return }
                j.reply(FoxResponse(status: "read"))
                self.fox.show(.heart, for: 1.5)
                self.farm.messageRead()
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
