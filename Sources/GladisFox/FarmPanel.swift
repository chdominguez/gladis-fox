import AppKit
import FoxCore
import SwiftUI

/// What the panel shows: the garden's state, plus which tab, cards and choices are open.
final class FarmModel: ObservableObject {
    enum Tab: String, CaseIterable {
        case today, garden, den, trips, shop, bag, album
        var title: String { rawValue.capitalized }
        var icon: Sprite {
            switch self {
            case .today: FoxArt.sunIcon; case .garden: FoxArt.gardenIcon; case .den: FoxArt.denIcon; case .trips: FoxArt.packIcon
            case .shop: FoxArt.shopIcon; case .bag: FoxArt.bagIcon; case .album: FoxArt.albumIcon
            }
        }
    }
    enum Aisle: String, CaseIterable { case seeds, garden, den, clothes
        var icon: Sprite { switch self { case .seeds: FoxArt.icon(Good.carrot); case .garden: FoxArt.icon(Item.sprinkler); case .den: FoxArt.icon(Furnishing.fairyLights); case .clothes: FoxArt.icon(Item.strawHat) } }
    }
    enum Page: String, CaseIterable { case postcards, souvenirs, guests, stickers
        var icon: Sprite { switch self { case .postcards: FoxArt.mailIcon; case .souvenirs: FoxArt.icon(Souvenir.shell); case .guests: FoxArt.icon(Guest.rabbit); case .stickers: FoxArt.icon(Sticker.explorer) } }
    }
    @Published var state = FarmState()
    @Published var tab = Tab.today
    @Published var aisle = Aisle.seeds
    @Published var page = Page.postcards
    @Published var plot: Int?
    /// The selected card in the current grid.
    @Published var pick: String?
    @Published var snack: Good?
    @Published var charm: Good?
    @Published var friendGoes = false
    @Published var note = ""
    @Published var names: [String] = []
    @Published var weather = ""
}

struct PixelIcon: View {
    let sprite: Sprite
    var size: CGFloat = 22
    var body: some View {
        Image(decorative: sprite.image, scale: 1).interpolation(.none).resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
}

struct FarmView: View {
    @ObservedObject var model: FarmModel
    unowned let farm: FarmController
    private var s: FarmState { model.state }
    private static let green = Color(red: 0.5, green: 0.69, blue: 0.41), amber = Color(red: 0.95, green: 0.72, blue: 0.27), red = Color(red: 0.88, green: 0.36, blue: 0.3)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            ForEach(Array(model.names.enumerated()), id: \.offset) { i, n in needs(n, friend: i == 1) }
            tabs
            Group {
                switch model.tab {
                case .today: today
                case .garden: garden
                case .den: den
                case .trips: trips
                case .shop: shop
                case .bag: bag
                case .album: album
                }
            }.frame(height: 272, alignment: .top)
            // Always there, so the window doesn't jump.
            text(model.note.isEmpty ? " " : model.note, 11, .medium, BubbleView.fox).lineLimit(1).help(model.note)
        }
        .padding(12)
        .frame(width: 372, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(BubbleView.paper))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(BubbleView.ink, lineWidth: 2))
        .padding(3)
        .environment(\.colorScheme, .light)
    }

    // MARK: Pieces

    private func text(_ t: String, _ size: CGFloat = 12, _ w: Font.Weight = .semibold, _ c: Color = BubbleView.ink) -> some View {
        Text(t).font(.system(size: size, weight: w, design: .rounded)).foregroundStyle(c)
    }

    private func bar(_ v: Double, _ c: Color, height: CGFloat = 7) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(.white)
                Rectangle().fill(c).frame(width: g.size.width * min(1, max(0, v)))
            }.overlay(Rectangle().stroke(BubbleView.ink, lineWidth: 1))
        }.frame(height: height)
    }

    private func price(_ n: Int, _ size: CGFloat = 10) -> some View {
        HStack(spacing: 2) { PixelIcon(sprite: FoxArt.coinIcon, size: size + 2); text("\(n)", size) }
    }

    static func time(_ t: Double) -> String {
        let m = max(1, Int((t / 60).rounded(.up)))
        return m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) m"
    }

    /// One picture card. `badge` is the small line under the title.
    private func card(_ id: String, _ icon: Sprite, _ title: String, on: Bool? = nil, dim: Bool = false, hidden: Bool = false, size: CGFloat = 26,
                      action: (() -> Void)? = nil, @ViewBuilder badge: () -> some View) -> some View {
        let sel = on ?? (model.pick == id)
        return Button { if let action { action() } else { model.pick = sel ? nil : id; model.note = "" } } label: {
            VStack(spacing: 2) {
                PixelIcon(sprite: icon, size: size).brightness(hidden ? -1 : 0).opacity(hidden ? 0.25 : dim ? 0.45 : 1)
                text(title, 9).lineLimit(1).minimumScaleFactor(0.75)
                badge()
            }
            .frame(maxWidth: .infinity).padding(.vertical, 4).padding(.horizontal, 2)
            .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(sel ? 1 : 0.55)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(sel ? BubbleView.fox : BubbleView.ink.opacity(0.4), lineWidth: sel ? 2 : 1))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(sel ? .isSelected : [])
    }

    private func grid(_ n: Int = 4, @ViewBuilder _ cards: () -> some View) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: n), spacing: 5, content: cards)
            .padding(2)
    }

    /// Cards that scroll, with a fixed strip under them about the selected one.
    private func shelf(@ViewBuilder _ content: () -> some View, @ViewBuilder detail: () -> some View) -> some View {
        VStack(spacing: 6) {
            ScrollView { content() }.scrollIndicators(.never).frame(maxHeight: .infinity)
            HStack(spacing: 8) { detail() }
                .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.55)))
        }
    }

    private func about(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { text(title).lineLimit(1); text(sub, 9.5, .medium).opacity(0.7).lineLimit(1).minimumScaleFactor(0.8) }
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hint(_ t: String) -> some View { text(t, 11, .medium).opacity(0.65) }

    /// The buy button, or why you can't yet.
    @ViewBuilder private func buy(_ cost: Int, level: Int, needs den: DenTier? = nil, _ title: String = "Buy", _ f: @escaping (inout FarmState) throws -> Void) -> some View {
        if let den, s.denTier < den.rawValue { need("Needs the \(den.title.lowercased())") }
        else if s.level < level { need("Level \(level)") }
        else {
            PixelButton(title: "\(title) \(cost)", primary: s.coins >= cost, icon: FoxArt.coinIcon) { farm.act(f) }
                .disabled(s.coins < cost).opacity(s.coins < cost ? 0.5 : 1).help(s.coins < cost ? "\(cost - s.coins) coins to go" : "")
        }
    }
    private func need(_ t: String) -> some View { HStack(spacing: 3) { PixelIcon(sprite: FoxArt.lockIcon, size: 14); text(t, 11, .medium) }.opacity(0.75).fixedSize() }

    private func segments<T: RawRepresentable & CaseIterable & Hashable>(_ sel: T, icon: @escaping (T) -> Sprite, _ set: @escaping (T) -> Void) -> some View where T.RawValue == String {
        HStack(spacing: 4) {
            ForEach(Array(T.allCases), id: \.self) { a in
                Button { set(a); model.pick = nil; model.note = "" } label: {
                    HStack(spacing: 3) { PixelIcon(sprite: icon(a), size: 14); text(a.rawValue.capitalized, 10) }
                        .frame(maxWidth: .infinity).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(a == sel ? BubbleView.fox.opacity(0.28) : .clear))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(a == sel ? .isSelected : [])
            }
        }
    }

    // MARK: Top

    private var header: some View {
        HStack(spacing: 5) {
            PixelIcon(sprite: FoxArt.heartIcon, size: 16)
            text("Level \(s.level)")
            bar(s.levelProgress, BubbleView.fox).frame(width: 60)
                .help(s.level < 10 ? "\(FarmState.points(for: s.level + 1) - s.friendship) friendship to level \(s.level + 1)" : "Best friends forever")
            Spacer()
            text(model.weather, 11, .medium).opacity(0.7)
            Spacer()
            PixelIcon(sprite: FoxArt.coinIcon, size: 16)
            text("\(s.coins)").monospacedDigit()
        }
    }

    private func needs(_ name: String, friend: Bool) -> some View {
        let n = friend ? s.friend : s.kit
        return HStack(spacing: 6) {
            PixelIcon(sprite: FoxArt.headIcon(friend ? .yellow : .orange), size: 20)
            text(name, 11).frame(width: 40, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
            if let t = s.trip, t.friend == friend {
                PixelIcon(sprite: FoxArt.packIcon, size: 14)
                text("On a trip, back in \(Self.time(t.remaining(Date())))", 11, .medium).opacity(0.75)
                Spacer()
            } else {
                ForEach([("Food", FoxArt.foodIcon, n.food), ("Energy", FoxArt.energyIcon, n.energy), ("Fun", FoxArt.ballIcon, n.fun), ("Love", FoxArt.heartIcon, n.love)], id: \.0) { label, icon, v in
                    HStack(spacing: 3) {
                        PixelIcon(sprite: icon, size: 14)
                        bar(v / 100, v < 30 ? Self.red : v < 60 ? Self.amber : Self.green)
                    }
                    .help("\(label): \(Int(v)) of 100")
                    .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue("\(Int(v)) of 100")
                }
            }
        }.frame(height: 20)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(FarmModel.Tab.allCases, id: \.self) { t in
                let on = model.tab == t
                Button { model.tab = t; model.pick = nil; model.note = ""; farm.panelChanged() } label: {
                    VStack(spacing: 1) { PixelIcon(sprite: t.icon, size: 22); text(t.title, 9.5, .bold, on ? .white : BubbleView.ink) }
                        .frame(maxWidth: .infinity).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? BubbleView.fox : .white))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(BubbleView.ink, lineWidth: 1.5))
                        .overlay(alignment: .topTrailing) {
                            if news(t) { Circle().fill(Self.red).overlay(Circle().stroke(BubbleView.ink, lineWidth: 1)).frame(width: 9, height: 9).offset(x: 3, y: -3) }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(t.title + (news(t) ? ", something new" : "")).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// A dot on tabs with something waiting.
    private func news(_ t: FarmModel.Tab) -> Bool {
        switch t {
        case .today: s.wishes.contains { s.canGrant($0) }
        case .garden: s.plots.contains { $0.ripe }
        case .album: !s.unread.isEmpty
        default: false
        }
    }

    // MARK: Today

    private var today: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack { text("Today's wishes"); Spacer(); PixelIcon(sprite: FoxArt.giftIcon, size: 14); text("All three: +\(FarmState.allWishesBonus) coins", 10, .medium).opacity(0.7) }
            ForEach(s.wishes, id: \.deed) { w in
                let done = s.granted.contains(w.deed), n = s.progress(w)
                HStack(spacing: 8) {
                    PixelIcon(sprite: FoxArt.icon(w.deed), size: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack { text(w.title); Spacer(); text("\(n)/\(w.goal)", 10, .medium).opacity(0.7) }
                        bar(Double(n) / Double(w.goal), Self.green)
                    }
                    Group {
                        if done { PixelIcon(sprite: FoxArt.checkIcon, size: 20) }
                        else if s.canGrant(w) { PixelButton(title: "+\(w.reward)", primary: true, icon: FoxArt.coinIcon) { farm.act { try $0.grant(w) } } }
                        else { price(w.reward, 11) }
                    }.frame(width: 66)
                }
                .padding(6).background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.55))).opacity(done ? 0.6 : 1)
            }
            Divider().padding(.vertical, 1)
            if let f = s.focus {
                HStack(spacing: 8) {
                    PixelIcon(sprite: FoxArt.focusIcon, size: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        text("Focus time: \(Self.time(f.remaining(Date()))) left")
                        bar(f.progress(Date()), BubbleView.fox, height: 9)
                    }
                    PixelButton(title: "Stop") { farm.act { $0.stopFocus() } }
                }
                hint("The foxes are napping. They'll bring you something.")
            } else {
                HStack(spacing: 6) {
                    PixelIcon(sprite: FoxArt.focusIcon, size: 24)
                    text("Focus together")
                    Spacer()
                    ForEach(FocusSession.lengths, id: \.self) { n in PixelButton(title: "\(n) min") { farm.act { try $0.startFocus(minutes: n) } } }
                }
                hint("They nap while you work, then bring you coins.")
            }
        }
    }

    // MARK: Garden

    private var garden: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                ForEach(s.plots.indices, id: \.self) { i in
                    let p = s.plots[i]
                    card("plot\(i)", p.crop.map { FoxArt.icon($0.good) } ?? FoxArt.plotIcon, p.crop?.title ?? "Empty", on: model.plot == i, dim: p.crop == nil, action: { model.plot = i; model.note = "" }) {
                        if p.crop == nil { text("Sow", 9, .medium).opacity(0.6) }
                        else if p.ripe { text("Ripe!", 9, .bold, BubbleView.fox) }
                        else { HStack(spacing: 1) { if !p.dry { PixelIcon(sprite: FoxArt.waterIcon, size: 9) }; text(Self.time(p.remaining), 8, .medium).lineLimit(1).minimumScaleFactor(0.7) } }
                    }
                }
            }
            if let i = model.plot, s.plots.indices.contains(i) {
                let p = s.plots[i]
                if let c = p.crop {
                    HStack(spacing: 10) {
                        PixelIcon(sprite: FoxArt.icon(c.good), size: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            text(p.ripe ? "\(c.title) is ripe" : "\(c.title), \(p.dry ? "a bit dry" : "watered")")
                            bar(p.grown / c.growTime, Self.green, height: 9)
                            hint("Sells for \(c.good.price) · loves \(c.season.rawValue)")
                        }
                        if p.ripe { PixelButton(title: "Pick", primary: true, icon: FoxArt.bagIcon) { farm.act { try $0.harvest(i, southern: farm.settings.southern) } } }
                        else if p.dry { PixelButton(title: "Water", primary: true, icon: FoxArt.waterIcon) { farm.act { try $0.water(i) } } }
                    }.padding(8).background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.55)))
                } else {
                    text("What shall we sow?", 12, .medium)
                    grid {
                        ForEach(Crop.allCases.filter { s.hasSeed($0) }, id: \.self) { c in
                            card(c.rawValue, FoxArt.icon(c.good), c.title + (c.seedPrice == 0 ? "" : " ×\(s.seeds[c, default: 0])"), action: { farm.act { try $0.plant(c, in: i) } }) {
                                HStack(spacing: 2) { PixelIcon(sprite: FoxArt.clockIcon, size: 10); text(Self.time(c.growTime), 9, .medium).opacity(0.7) }
                            }
                        }
                    }
                    PixelButton(title: "More seeds", icon: FoxArt.shopIcon) { model.tab = .shop; model.aisle = .seeds; model.pick = nil }
                }
            } else { hint("Pick a plot. The foxes do the watering and the harvest.") }
        }
    }

    // MARK: Den

    private var den: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 10) {
                let art = FoxArt.den(DenScene(tier: s.den, placed: s.placed, lampOn: true))
                Image(decorative: art.image, scale: 1).interpolation(.none).resizable().aspectRatio(contentMode: .fit).frame(width: 104, height: 96, alignment: .bottom)
                VStack(alignment: .leading, spacing: 5) {
                    text(s.den.title, 15, .bold)
                    HStack(spacing: 3) { PixelIcon(sprite: FoxArt.energyIcon, size: 14); text("Comfort \(s.comfort)", 11, .medium) }
                        .help("Better naps, and guests come more often")
                    if let n = s.den.next {
                        hint("Next: \(n.title.lowercased()), with 2 more spots")
                        buy(n.price, level: n.level, "Build") { try $0.upgradeDen() }
                    } else { hint("As cozy as it gets.") }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            shelf { furnishings } detail: { furnishingDetail }
        }
    }

    private var furnishings: some View {
        grid {
            ForEach(Furnishing.allCases, id: \.self) { f in
                let up = s.placed[f.spot] == f, open = s.denTier >= f.spot.tier, mine = s.furnishings.contains(f)
                card(f.rawValue, FoxArt.icon(f), f.title, dim: !open) {
                    if up { HStack(spacing: 2) { PixelIcon(sprite: FoxArt.checkIcon, size: 10); text("Up", 9, .medium) } }
                    else if mine { text("Yours", 9, .medium).opacity(0.6) }
                    else if !open { PixelIcon(sprite: FoxArt.lockIcon, size: 12) }
                    else { price(f.price) }
                }
            }
        }
    }

    @ViewBuilder private var furnishingDetail: some View {
        if let f = model.pick.flatMap(Furnishing.init(rawValue:)) {
            let mine = s.furnishings.contains(f), up = s.placed[f.spot] == f
            about(f.title, "\(f.spot.title) · +1 comfort")
            if mine { PixelButton(title: up ? "Take down" : "Put up", primary: !up) { farm.act { try $0.place(f) } } }
            else { buy(f.price, level: 1, needs: DenTier(rawValue: f.spot.tier)) { try $0.buy(f) } }
        } else { hint("One thing fits in each spot.") }
    }

    // MARK: Trips

    private var trips: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let t = s.trip {
                let who = t.friend ? farm.settings.friendName : farm.settings.name
                VStack(spacing: 10) {
                    PixelIcon(sprite: FoxArt.packIcon, size: 64)
                    text("\(who) is on a trip", 15, .bold)
                    text(t.charm == nil ? "Where to? The postcard will tell." : "The \(t.charm!.rawValue) shows the way to \(t.place.title).", 11, .medium).opacity(0.7)
                    bar(t.progress(Date()), BubbleView.fox, height: 10).frame(width: 240)
                    text("Back in \(Self.time(t.remaining(Date())))")
                    PixelButton(title: "Call back", icon: FoxArt.callIcon) { farm.act { try $0.callBack() } }.help("Everything packed goes back in the pantry")
                    if !t.friend { hint("If your agent needs \(who), they pop back and then carry on.") }
                }.frame(maxWidth: .infinity).padding(.top, 14)
            } else {
                HStack(spacing: 6) {
                    text("Who goes?")
                    Spacer()
                    ForEach(Array(model.names.enumerated()), id: \.offset) { i, n in
                        PixelButton(title: n, primary: goer == (i == 1), icon: FoxArt.headIcon(i == 1 ? .yellow : .orange)) { model.friendGoes = i == 1 }
                    }
                }
                let foods = Good.allCases.filter { $0.food > 0 && s.bag[$0, default: 0] > 0 }
                let charms = Place.allCases.compactMap(\.charm).filter { s.bag[$0, default: 0] > 0 }
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        text("Snack", 11); if foods.isEmpty { hint("The pantry is empty. Pick a crop first.") }
                        grid(5) { ForEach(foods, id: \.self) { g in
                            card("snack" + g.rawValue, FoxArt.icon(g), g.title, on: snack == g, action: { model.snack = g; model.note = "" }) { text("×\(s.bag[g, default: 0])", 9, .medium).opacity(0.65) }
                        } }
                        text("Lucky charm (optional)", 11)
                        if charms.isEmpty { hint("A feather, mushroom, honey or flower picks the place.") }
                        grid(5) { ForEach(charms, id: \.self) { g in
                            card("charm" + g.rawValue, FoxArt.icon(g), g.title, on: model.charm == g, action: { model.charm = model.charm == g ? nil : g; model.note = "" }) { text("×\(s.bag[g, default: 0])", 9, .medium).opacity(0.65) }
                        } }
                    }
                }.scrollIndicators(.never)
                HStack(spacing: 8) {
                    let place = charm.flatMap { c in Place.allCases.first { $0.charm == c } }
                    about(place?.title ?? "A surprise", place.map { "Takes \(Self.time($0.duration))" } ?? "Half an hour to three hours. Better snacks, rarer finds")
                    PixelButton(title: "Set off", primary: true, icon: FoxArt.packIcon) {
                        if let g = snack {
                            let c = charm, f = goer, speed = farm.settings.farmSpeed
                            farm.act { try $0.leave(friend: f, snack: g, charm: c, roll: .random(in: 0..<1), speed: speed) }
                            model.charm = nil
                        }
                    }.disabled(snack == nil || s.focus != nil).opacity(snack == nil || s.focus != nil ? 0.5 : 1).help(s.focus != nil ? "After focus time" : "")
                }
            }
        }
    }
    private var goer: Bool { model.friendGoes && model.names.count > 1 }
    private var snack: Good? { model.snack.flatMap { s.bag[$0, default: 0] > 0 ? $0 : nil } ?? s.snack }
    private var charm: Good? { model.charm.flatMap { s.bag[$0, default: 0] > 0 ? $0 : nil } }

    // MARK: Shop

    private var shop: some View {
        VStack(spacing: 6) {
            segments(model.aisle, icon: \.icon) { model.aisle = $0 }
            shelf {
                switch model.aisle {
                case .seeds:
                    grid { ForEach(Crop.allCases.filter { ($0.seedPrice ?? 0) > 0 }, id: \.self) { c in
                        card(c.rawValue, FoxArt.icon(c.good), c.title, dim: s.level < c.level) { tag(c.seedPrice!, level: c.level) }
                    } }
                case .garden:
                    grid {
                        if let n = s.nextPlot { card("plot", FoxArt.plotIcon, "New plot", dim: s.level < n.level) { tag(n.price, level: n.level) } }
                        items(Item.allCases.filter { !$0.wearable })
                    }
                case .den: furnishings
                case .clothes: grid { items(Item.allCases.filter(\.wearable)) }
                }
            } detail: {
                if model.aisle == .den { furnishingDetail }
                else if let c = model.pick.flatMap(Crop.init(rawValue:)), let p = c.seedPrice {
                    about("\(c.title) seed" + (s.seeds[c].map { " (you have \($0))" } ?? ""), "\(Self.time(c.growTime)) · sells for \(c.good.price) · loves \(c.season.rawValue)")
                    buy(p, level: c.level) { try $0.buySeed(c) }
                } else if model.pick == "plot", let n = s.nextPlot {
                    about("Another plot", "Plot \(s.plots.count + 1) of \(FarmState.maxPlots)")
                    buy(n.price, level: n.level) { try $0.buyPlot() }
                } else if let i = model.pick.flatMap(Item.init(rawValue:)) {
                    about(i.title, i.perk)
                    if s.items.contains(i) { text(i.wearable ? "In your bag" : "In the garden", 11, .medium).opacity(0.7).fixedSize() }
                    else { buy(i.price, level: i.level) { try $0.buy(i) } }
                } else { hint("Pick something to see what it does.") }
            }
        }
    }

    @ViewBuilder private func tag(_ p: Int, level: Int) -> some View {
        if s.level < level { HStack(spacing: 2) { PixelIcon(sprite: FoxArt.lockIcon, size: 11); text("Level \(level)", 9, .medium) } } else { price(p) }
    }

    private func items(_ list: [Item]) -> some View {
        ForEach(list, id: \.self) { i in
            card(i.rawValue, FoxArt.icon(i), i.title, dim: s.level < i.level && !s.items.contains(i)) {
                if s.items.contains(i) { HStack(spacing: 2) { PixelIcon(sprite: FoxArt.checkIcon, size: 10); text("Yours", 9, .medium) } } else { tag(i.price, level: i.level) }
            }
        }
    }

    // MARK: Bag

    private var bag: some View {
        let goods = Good.allCases.filter { s.bag[$0, default: 0] > 0 }, clothes = s.items.filter(\.wearable)
        return shelf {
            VStack(alignment: .leading, spacing: 5) {
                text("Pantry", 11)
                if goods.isEmpty { hint("Nothing in the pantry yet.") }
                grid(5) { ForEach(goods, id: \.self) { g in card(g.rawValue, FoxArt.icon(g), g.title) { text("×\(s.bag[g, default: 0])", 9, .medium).opacity(0.65) } } }
                if !clothes.isEmpty { text("Wardrobe", 11) }
                grid(5) { ForEach(clothes, id: \.self) { c in
                    card("wear" + c.rawValue, FoxArt.icon(c), c.title) {
                        HStack(spacing: 1) {
                            if s.kitOutfit.has(c) { PixelIcon(sprite: FoxArt.headIcon(), size: 12) }
                            if model.names.count > 1, s.friendOutfit.has(c) { PixelIcon(sprite: FoxArt.headIcon(.yellow), size: 12) }
                        }.frame(height: 12)
                    }
                } }
            }
        } detail: {
            if let g = model.pick.flatMap(Good.init(rawValue:)), let n = s.bag[g] {
                if g.food > 0 {
                    ForEach(Array(model.names.enumerated()), id: \.offset) { i, who in
                        PixelButton(title: "Feed", icon: FoxArt.headIcon(i == 1 ? .yellow : .orange)) { farm.feed(g, friend: i == 1) }.help("Give one to \(who)").disabled(s.trip?.friend == (i == 1))
                    }
                } else { text(g.title) }
                Spacer(minLength: 0)
                PixelButton(title: "Sell \(g.price)", primary: true, icon: FoxArt.coinIcon) { farm.act { try $0.sell(g) } }
                if n > 1 { PixelButton(title: "All \(g.price * n)", icon: FoxArt.coinIcon) { farm.act { try $0.sell(g, count: n) } }.help("Sell all \(n)") }
            } else if let c = model.pick.flatMap({ $0.hasPrefix("wear") ? Item(rawValue: String($0.dropFirst(4))) : nil }) {
                about(c.title, "Who wears it?")
                ForEach(Array(model.names.enumerated()), id: \.offset) { i, n in
                    PixelButton(title: n, primary: (i == 0 ? s.kitOutfit : s.friendOutfit).has(c), icon: FoxArt.headIcon(i == 1 ? .yellow : .orange)) { farm.act { try $0.wear(c, friend: i == 1) } }
                }
            } else { hint("Pick something to share, sell or wear.") }
        }
    }

    // MARK: Album

    private var album: some View {
        VStack(spacing: 6) {
            segments(model.page, icon: \.icon) { model.page = $0 }
            shelf {
                switch model.page {
                case .postcards:
                    grid(3) { ForEach(Place.allCases, id: \.self) { p in postcard(p) } }
                case .souvenirs:
                    grid { ForEach(Souvenir.allCases, id: \.self) { v in
                        let n = s.souvenirs[v, default: 0]
                        card(v.rawValue, FoxArt.icon(v), n > 0 ? v.title : "???", hidden: n == 0) { text(n > 1 ? "×\(n)" : v.rare ? "Rare" : " ", 9, .medium).opacity(0.65) }
                    } }
                case .guests:
                    grid { ForEach(Guest.allCases, id: \.self) { g in
                        let n = s.guests[g, default: 0]
                        card(g.rawValue, FoxArt.icon(g), n > 0 ? g.title : "???", hidden: n == 0, size: 34) {
                            HStack(spacing: 1) { ForEach(0..<Guest.friendsAfter, id: \.self) { i in PixelIcon(sprite: FoxArt.heartIcon, size: 10).opacity(i < n ? 1 : 0.2) } }
                        }
                    } }
                case .stickers:
                    grid { ForEach(Sticker.allCases, id: \.self) { k in
                        let got = s.stickers.contains(k)
                        card(k.rawValue, FoxArt.icon(k), k.title, dim: !got, size: 30) {
                            if got { PixelIcon(sprite: FoxArt.checkIcon, size: 11) } else { text("\(k.progress(s))/\(k.goal)", 9, .medium).opacity(0.65) }
                        }
                    } }
                }
            } detail: { albumDetail }
        }
        .onDisappear { farm.readPost() }
    }

    private func postcard(_ p: Place) -> some View {
        let n = s.postcards[p, default: 0], sel = model.pick == p.rawValue
        return Button { model.pick = sel ? nil : p.rawValue } label: {
            VStack(spacing: 2) {
                if n > 0 {
                    Image(decorative: FoxArt.postcard(p, friend: s.friendCards.contains(p)).image, scale: 1).interpolation(.none).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Rectangle().fill(BubbleView.ink.opacity(0.08)).aspectRatio(CGFloat(FoxArt.cardW) / CGFloat(FoxArt.cardH), contentMode: .fit)
                        .overlay(PixelIcon(sprite: FoxArt.lockIcon, size: 22).opacity(0.45))
                }
                text(n > 0 ? p.title : "???", 9)
            }
            .padding(4).background(Rectangle().fill(.white)).overlay(Rectangle().stroke(sel ? BubbleView.fox : BubbleView.ink.opacity(0.5), lineWidth: sel ? 2 : 1))
            .overlay(alignment: .topTrailing) { if s.unread.contains(p) { text("New", 9, .bold, .white).padding(.horizontal, 4).background(Capsule().fill(Self.red)).offset(x: 3, y: -4) } }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(n > 0 ? p.title : "Unknown place").accessibilityAddTraits(sel ? .isSelected : [])
    }

    @ViewBuilder private var albumDetail: some View {
        if let p = model.pick.flatMap(Place.init(rawValue:)) {
            let n = s.postcards[p, default: 0]
            about(n > 0 ? p.title : "Somewhere new", n > 0 ? "\(n) \(n == 1 ? "trip" : "trips") · \(Self.time(p.duration))" + (p.charm.map { " · charm: \($0.rawValue)" } ?? "") : p.clue)
        } else if let v = model.pick.flatMap(Souvenir.init(rawValue:)) {
            let known = s.postcards[v.place] != nil
            about(s.souvenirs[v] != nil ? v.title : "Not found yet", (known ? "From \(v.place.title)" : "From somewhere you haven't been") + (v.rare ? " · rare: pack a better snack" : ""))
        } else if let g = model.pick.flatMap(Guest.init(rawValue:)) {
            let n = s.guests[g, default: 0]
            about(n > 0 ? g.title : "Someone shy", n >= Guest.friendsAfter ? "Left you a keepsake: \(g.keepsake.lowercased())" : g.clue)
        } else if let k = model.pick.flatMap(Sticker.init(rawValue:)) {
            about(k.title, k.hint)
            if !s.stickers.contains(k) { price(k.reward, 11) }
        } else {
            switch model.page {
            case .postcards: hint("\(s.postcards.count) of \(Place.allCases.count) postcards")
            case .souvenirs: hint("\(s.souvenirs.count) of \(Souvenir.allCases.count) souvenirs")
            case .guests: hint("\(s.guests.count) of \(Guest.allCases.count) guests. After 3 visits they leave a gift.")
            case .stickers: hint("\(s.stickers.count) of \(Sticker.allCases.count) stickers")
            }
        }
    }
}

/// Opens above the garden. Clicking anywhere else closes it; it never takes the keyboard.
final class FarmPanel: NSPanel {
    private let model = FarmModel()
    private unowned let farm: FarmController
    private let host: FirstClickHostingView<FarmView>
    private var outside: Any?

    init(_ farm: FarmController) {
        self.farm = farm
        host = FirstClickHostingView(rootView: FarmView(model: model, farm: farm))
        super.init(contentRect: CGRect(x: 0, y: 0, width: 378, height: 400), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        level = .floating + 1
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false; isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        contentView = host
    }
    override var canBecomeKey: Bool { true }

    /// A click in the garden: a plot opens it, the basket opens wherever you were last. Again to close.
    func toggle(plot: Int?) {
        if isVisible, plot == nil || (model.tab == .garden && model.plot == plot) { close(); return }
        show(plot == nil ? model.tab : .garden, plot: plot)
    }

    func show(_ tab: FarmModel.Tab, plot: Int?) {
        model.plot = plot; model.tab = tab; model.pick = nil; model.note = farm.news
        if tab == .album, farm.hasPost { model.page = .postcards }
        refresh(force: true)
        orderFrontRegardless()
        if outside == nil {
            outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.close() }
        }
    }

    override func close() {
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        if isVisible, model.tab == .album { farm.readPost() }
        orderOut(nil)
    }

    func note(_ s: String) { model.note = s }

    func refresh(force: Bool = false) {
        guard isVisible || force else { return }
        model.state = farm.state; model.names = farm.foxNames; model.weather = farm.weatherText
        fit()
    }

    /// Size to the content, standing on top of the garden.
    func fit() {
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize, g = farm.gardenFrame
        let v = farm.app.world.screens.first?.visible ?? g
        let f = CGRect(x: min(max(g.minX, v.minX + 4), v.maxX - size.width - 4), y: g.minY + 78, width: size.width, height: size.height)
        if frame != f { setFrame(f, display: true) }
    }
}

extension FarmController {
    /// A button in the panel: do it, and say so if it can't be done.
    func act(_ f: (inout FarmState) throws -> Void) {
        let before = news
        let e = change(f)
        setNote(e.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? (news == before ? "" : news))
    }
}
