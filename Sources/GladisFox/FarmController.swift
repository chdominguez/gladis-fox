import AppKit
import FoxCore

/// Runs the garden on the desktop: its window next to the den, the clock, the chores, visitors and saving.
/// The rules live in `FarmState`; this only connects them to the foxes and the screen.
final class FarmController {
    unowned let app: AppController
    private let store = FarmStore(url: URL(fileURLWithPath: FoxWire.socketPath).deletingLastPathComponent().appendingPathComponent("farm.json"))
    private(set) var state: FarmState
    private let panel = SpritePanel(size: CGSize(width: 10, height: 10), level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1))
    private let view = SpriteView(frame: .zero)
    private let keeper = Keeper()
    private var visitors = Visitors()
    private lazy var window = FarmPanel(self)
    private var scene: GardenScene?
    private var nextSecond = 0.0, nextFrame = 0.0, lastSecond = 0.0, lastSave = 0.0, now = 0.0
    private var ripeSince: [Int: Double] = [:]
    private var sky = Sky.clear, season = Season.spring, night = false
    /// The last nice thing that happened, shown in the panel.
    private(set) var news = ""
    private var guest = GuestVisit()
    /// When the traveller started saying goodbye. Long ago if she'd already left when the app closed.
    private var leaving: Double?

    var settings: Settings { app.settings }
    var foxNames: [String] { [settings.name] + (app.friend == nil ? [] : [settings.friendName]) }
    var weatherText: String { season.rawValue.capitalized + (sky == .clear ? "" : sky == .rain ? " · raining" : " · snowing") }
    var focusing: Bool { settings.garden && state.focus != nil }
    /// A postcard you haven't seen.
    var hasPost: Bool { settings.garden && !state.unread.isEmpty }
    var report: FarmReport {
        FarmReport(state, season: season, sky: sky, foxes: [(settings.name, state.kit)] + (app.friend == nil ? [] : [(settings.friendName, state.friend)]))
    }

    init(_ app: AppController) {
        self.app = app
        state = store.load()
        if state.trip != nil { leaving = -.infinity }
        panel.contentView = view
        panel.ignoresMouseEvents = true
        keeper.isHungry = { [weak self] f in self.map { $0.state[keyPath: $0.path(f)].food < 45 } ?? false }
        keeper.todo = { [weak self] in self?.chores() ?? [] }
        keeper.place = { [weak self] in self?.place($0) }
        keeper.perform = { [weak self] in self?.perform($0, $1) }
        view.onMouseDown = { [weak self] e in self?.click(e) }
    }

    func start() {
        if settings.farmSpeed > 1 { visitors.summon(); guest.summon() }
        apply()
    }

    /// Garden switched on or off.
    func apply() {
        if settings.garden {
            second(0)
            layout()
            panel.orderFrontRegardless()
        } else {
            save()
            keeper.stopAll(now: now)
            window.close()
            panel.orderOut(nil)
            appear()
            app.statusItem?.button?.title = ""
            app.duo?.eager = false
            for b in app.bodies { b.fox.mood = Needs(); b.fox.outfit = Outfit() }
        }
    }

    func save() {
        do { try store.save(state) } catch { NSLog("GladisFox: could not save the garden: \(error)") }
        lastSave = now
    }

    /// Runs a garden action, saves, and refreshes. Returns what went wrong, if anything.
    @discardableResult
    func change(_ f: (inout FarmState) throws -> Void) -> String? {
        do { try f(&state) } catch { return "\(error)" }
        award()
        dress()
        app.updateDen()
        save()
        layout()
        redraw()
        window.refresh()
        return nil
    }

    private func award() {
        let won = state.awardStickers()
        guard !won.isEmpty else { return }
        news = "New sticker: " + won.map(\.title).joined(separator: ", ")
        app.play("Pop")
    }

    private func path(_ f: Fox) -> WritableKeyPath<FarmState, Needs> { f === app.friend?.fox ? \.friend : \.kit }
    private func name(_ f: Fox) -> String { f === app.friend?.fox ? settings.friendName : settings.name }

    // MARK: Every frame

    func tick(_ inp: Inputs) {
        guard settings.garden else { return }
        now = inp.now
        travel()
        for b in app.bodies { for e in b.fox.takeEvents() { happened(e, b.fox) } }
        keeper.update(inp, world: app.world, foxes: app.bodies.map(\.fox), duo: app.duo)
        if now >= nextSecond { nextSecond = now + 1; second(min(5, now - lastSecond)); lastSecond = now }

        let grown = state.plots.indices.filter { state.plots[$0].crop != nil && state.plots[$0].stage >= 2 }
        if visitors.update(now: now, plots: grown, calm: inp.quiet || inp.userIdle > 300, day: !night && sky == .clear, scarecrow: state.items.contains(.scarecrow)) {
            news = "The crow left a feather behind"
            change { $0.bag[.feather, default: 0] += 1 }
        }
        // Animated only when something moves; otherwise `redraw` finds an equal scene and does nothing.
        if now >= nextFrame { nextFrame = now + 0.125; redraw() }

        let m = inp.cursor
        let ignore = !view.hit(CGPoint(x: m.x - panel.frame.minX, y: m.y - panel.frame.minY))
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    private func second(_ dt: Double) {
        let date = Date(), hour = Calendar.current.component(.hour, from: date)
        season = Weather.season(date, southern: settings.southern)
        sky = Weather.sky(date, southern: settings.southern)
        night = hour >= 18 || hour < 8
        state.advance(to: date, asleep: app.fox.activity == .sleep, southern: settings.southern, speed: settings.farmSpeed)
        if let h = state.comeHome(roll: .random(in: 0..<1)) {
            let who = h.trip.friend ? settings.friendName : settings.name
            news = "\(who) is back from \(h.trip.place.title) with a \(h.souvenir.title.lowercased())"
            change { _ in }
        }
        if let r = state.finishFocus(roll: .random(in: 0..<1)) {
            var got = r.coins > 0 ? "\(r.coins) coins" : ""
            if let c = r.seed { got += (got.isEmpty ? "" : " and ") + "a \(c.rawValue) seed" }
            let span = "\(r.minutes) minute\(r.minutes == 1 ? "" : "s")"
            news = "\(span) of focus" + (got.isEmpty ? "" : ": \(got)")
            change { _ in }
            app.enqueue(FoxRequest(cmd: "focus-done", text: "\(span), well done!" + (got.isEmpty ? "" : " I found you \(got).") + " Time for a stretch?"), client: nil)
        }
        app.statusItem?.button?.title = state.focus.map { " " + FarmView.time($0.remaining(date)) } ?? ""
        let liked = Guest.allCases.filter { $0.likes(state, sky: sky, night: night) }
        if let g = guest.update(now: now, liked: liked, met: state.guests, calm: settings.quietNow || app.userIdle > 300, comfort: state.comfort) {
            var gift = false
            change { gift = $0.visited(by: g) }
            news = "\(g.title) is visiting" + (gift ? " and brought you a keepsake: \(g.keepsake.lowercased())" : "")
        }
        for b in app.bodies {
            let p = path(b.fox)
            switch b.fox.activity {
            case .nap: state[keyPath: p].add(\.energy, 1.2 * dt * (1 + 0.1 * Double(state.comfort)))
            case .sleep: state[keyPath: p].add(\.energy, 0.02 * dt)
            default: if b.fox.stateName == "running" { state[keyPath: p].add(\.energy, -0.03 * dt) }
            }
            b.fox.mood = state[keyPath: p]
        }
        app.duo?.eager = min(state.kit.fun, state.friend.fun) < 40
        for i in state.plots.indices {
            if state.plots[i].ripe { if ripeSince[i] == nil { ripeSince[i] = now } } else { ripeSince[i] = nil }
        }
        award()
        dress()
        layout()
        if now - lastSave > 60 { save() }
        if window.isVisible { window.refresh() }
    }

    private func dress() {
        guard settings.garden else { return }
        app.fox.outfit = state.kitOutfit
        app.friend?.fox.outfit = state.friendOutfit
    }

    // MARK: Trips

    /// Hides the fox who is on a trip. She walks home and slips away; if your agent needs Kit she pops back, then leaves again.
    private func travel() {
        let body: FoxBody? = state.trip.flatMap { $0.friend ? app.friend : app.kit }
        let needed = body === app.kit && (app.current != nil || !app.queue.isEmpty)
        if app.awayBody != nil, app.awayBody !== body || needed { appear() }
        guard let body, !needed else {
            if leaving != nil {
                leaving = nil
                if app.current == nil { for b in app.bodies where b.fox.task == .home { b.fox.task = nil } }
            }
            return
        }
        guard app.awayBody == nil else { return }
        if leaving == nil || body.fox.motion == .held {
            leaving = now
            app.duo?.stop()
            body.fox.wake()
        }
        if body.fox.task != .home { body.fox.task = .home }
        if (body.fox.arrived && body.fox.atHome) || now - leaving! > 15, body.fox.motion != .held {
            body.fox.task = nil
            app.duo?.stop()
            body.panel.orderOut(nil)
            app.awayBody = body
        }
    }

    private func appear() {
        leaving = nil
        guard let b = app.awayBody else { return }
        app.awayBody = nil
        b.fox.task = nil
        b.fox.teleport(to: CGPoint(x: b.fox.homeX, y: app.homePoint.y + 30))
        b.fox.show(.heart, for: 2)
        b.panel.orderFrontRegardless()
    }

    // MARK: The window

    /// Next to the den; in the other corner when a permanent Dock leaves no room there.
    private func layout() {
        guard let s = app.world.screens.first, settings.garden else { return }
        let size = CGSize(width: CGFloat(FoxArt.gardenW(plots: state.plots.count)) * 2, height: CGFloat(FoxArt.gardenH) * 2)
        var x = app.denPanel.frame.maxX + 6
        if let d = s.dock, s.dockTop - s.frame.minY > 10, x + size.width > d.lowerBound, s.frame.maxX - d.upperBound > d.lowerBound - x {
            x = s.frame.maxX - size.width - 12
        }
        let f = CGRect(x: x, y: s.frame.minY, width: size.width, height: size.height)
        if panel.frame != f { panel.setFrame(f, display: true); view.frame = CGRect(origin: .zero, size: size); scene = nil; redraw() }
    }

    private func redraw() {
        var s = GardenScene(beds: state.plots.map { .init(crop: $0.crop, stage: $0.stage, wet: $0.water > 0) })
        s.decor = Set(state.items.filter { !$0.wearable })
        s.season = season; s.sky = sky; s.night = night
        s.pantry = min(5, state.bag.values.reduce(0, +))
        let w = FoxArt.gardenW(plots: state.plots.count)
        s.crow = visitors.crowFlyer(now: now, bedX: Int(FoxArt.bedX(min(visitors.plot, state.plots.count - 1))), width: w)
        s.butterfly = visitors.butterfly(now: now, width: w)
        if let g = guest.guest {
            let u = guest.arrival(now: now), spot = FoxArt.guestX(plots: state.plots.count)
            s.guest = g; s.guestX = spot + Int(CGFloat(w - spot) * (1 - u)); s.guestHappy = guest.greeted
            s.guestFrame = Int(now * 4) % 14 == 0 ? 1 : 0
        }
        if sky != .clear { s.frame = Int(now * 8) % 5200 }
        guard s != scene else { return }
        scene = s
        view.sprite = FoxArt.garden(s)
    }

    private func click(_ e: NSEvent) {
        if e.type == .rightMouseDown { app.popMenu(e, on: view); return }
        let p = view.convert(e.locationInWindow, from: nil)
        let x = Int(p.x / 2), y = Int(p.y / 2)
        if let c = scene?.crow, (c.x - 1...c.x + 12).contains(x), (c.y - 1...c.y + 7).contains(y) { visitors.shoo(now: now); return }
        if let g = scene?.guest, x >= scene!.guestX - 1, x < scene!.guestX + 17, y < 17 {
            if guest.greet() { app.play("Pop"); news = "You said hello to the \(g.title.lowercased()): \(FarmState.greetCoins) coins"; change { $0.greet(g) } }
            else { open(.album) }
            return
        }
        let i = (x - FoxArt.gardenLeft) / FoxArt.bedW
        guard x >= FoxArt.gardenLeft, state.plots.indices.contains(i) else { window.toggle(plot: nil); return }
        if state.plots[i].ripe {
            app.play("Pop")
            change { let h = try $0.harvest(i, southern: settings.southern); news = "You picked \(h.count) × \(h.good.rawValue)" }
        } else if state.plots[i].dry {
            change { try $0.water(i) }
        } else { window.toggle(plot: i) }
    }

    func open(_ tab: FarmModel.Tab = .garden) {
        guard settings.garden else { return }
        window.show(tab, plot: tab == .garden ? state.plots.firstIndex { $0.crop == nil } : nil)
    }
    /// The new postcards have been looked at.
    func readPost() { if hasPost { change { $0.unread = [] } } }
    func setNote(_ s: String) { window.note(s); DispatchQueue.main.async { [weak self] in self?.window.refresh() } }
    func panelChanged() { DispatchQueue.main.async { [weak self] in self?.window.refresh() } }
    var gardenFrame: CGRect { panel.frame }

    // MARK: Chores

    private func chores() -> [Keeper.Chore] {
        var out: [Keeper.Chore] = visitors.crow == .perched ? [.shoo] : []
        // Ripe crops stay up a couple of minutes so you get to see (or pick) them.
        let wait = 120 / settings.farmSpeed
        out += state.plots.indices.filter { state.plots[$0].ripe && now - (ripeSince[$0] ?? now) > wait }.map { .harvest($0) }
        out += state.plots.indices.filter { state.plots[$0].dry }.map { .water($0) }
        return out
    }

    private func place(_ c: Keeper.Chore) -> CGFloat? {
        func x(_ i: Int) -> CGFloat { panel.frame.minX + FoxArt.bedX(i) * 2 }
        switch c {
        case .water(let i): return state.plots.indices.contains(i) && state.plots[i].dry ? x(i) : nil
        case .harvest(let i): return state.plots.indices.contains(i) && state.plots[i].ripe ? x(i) : nil
        case .shoo: return visitors.crow == .perched ? x(visitors.plot) : nil
        case .eat: return app.fox.homeX
        }
    }

    private func perform(_ c: Keeper.Chore, _ f: Fox) -> Good? {
        var got: Good?
        switch c {
        case .water(let i): change { try $0.water(i) }
        case .harvest(let i):
            change { let h = try $0.harvest(i, southern: settings.southern); got = h.good; news = "\(name(f)) picked \(h.count) × \(h.good.rawValue)" }
        case .shoo:
            visitors.shoo(now: now); news = "\(name(f)) chased the crow away"
            let p = path(f)
            change { $0[keyPath: p].add(\.fun, 10); $0.tally(.crow) }
        case .eat:
            let isFriend = f === app.friend?.fox
            change { got = $0.eatAlone(friend: isFriend) }
        }
        return got
    }

    // MARK: Life

    private func happened(_ e: Fox.Event, _ f: Fox) {
        let p = path(f)
        switch e {
        case .petted: change { $0[keyPath: p].add(\.love, 15); $0.bond(.pet) }
        case .pounced: state[keyPath: p].add(\.fun, 8); state.tally(.play)
        case .strolled:
            state[keyPath: p].add(\.fun, 2)
            guard let t = state.find(roll: .random(in: 0..<1), pick: .random(in: 0..<1)) else { return }
            f.show(.exclaim, for: 1.2)
            switch t {
            case .coins(let n): news = "\(name(f)) found \(n) coins"
            case .good(let g): f.hold(.good(g), for: 5); news = "\(name(f)) found a \(g.rawValue)"
            case .seed(let c): f.hold(.good(c.good), for: 5); news = "\(name(f)) found a \(c.rawValue) seed"
            }
            change { _ in }
        }
    }

    func played(_ g: Duo.Game) {
        guard settings.garden, g != .nap else { return }
        change {
            for p in [\FarmState.kit, \FarmState.friend] { $0[keyPath: p].add(\.fun, 25); $0[keyPath: p].add(\.love, 5) }
            $0.bond(.game)
        }
    }

    func messageRead() { if settings.garden { change { $0.kit.add(\.love, 5) } } }

    func feed(_ g: Good, friend: Bool) {
        guard change({ try $0.feed(g, friend: friend) }) == nil, let f = friend ? app.friend?.fox : app.fox else { return }
        if f.isIdle || f.activity == .petted { f.hold(.good(g), for: 3); f.setActivity(.eat, for: 3) }
        f.show(.heart, for: 2)
    }
}
