import AppKit
import FoxCore
import SwiftUI

/// Borderless, transparent, never-activating window used for the fox and her den.
class SpritePanel: NSPanel {
    init(size: CGSize, level: NSWindow.Level) {
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        self.level = level
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Shows a sprite with nearest-neighbor scaling and forwards mouse events.
final class SpriteView: NSView {
    var sprite: Sprite? {
        didSet {
            guard sprite?.image !== oldValue?.image else { return }
            layer?.contents = sprite?.image
        }
    }
    var onMouseDown: ((NSEvent) -> Void)?
    var onMouseDragged: ((NSEvent) -> Void)?
    var onMouseUp: ((NSEvent) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.contentsGravity = .resize
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { onMouseDown?(e) }
    override func mouseDragged(with e: NSEvent) { onMouseDragged?(e) }
    override func mouseUp(with e: NSEvent) { onMouseUp?(e) }
    override func rightMouseDown(with e: NSEvent) { onMouseDown?(e) }

    /// Is the point (in window coordinates) on an opaque pixel?
    func hit(_ p: CGPoint) -> Bool {
        guard let s = sprite, bounds.width > 0 else { return false }
        let x = Int(p.x / bounds.width * CGFloat(s.width)), y = Int(p.y / bounds.height * CGFloat(s.height))
        for dx in -1...1 { for dy in -1...1 where s.opaque(x: x + dx, y: y + dy) { return true } }
        return false
    }
}

// MARK: - Speech bubble

final class BubbleModel: ObservableObject {
    @Published var title = "Kit"
    @Published var text = ""
    @Published var options: [String] = []
    @Published var freeText = false
    @Published var typed = ""
    var onAnswer: ((String) -> Void)?
}

struct BubbleView: View {
    @ObservedObject var model: BubbleModel
    @FocusState private var focused: Bool
    static let ink = Color(red: 0.23, green: 0.14, blue: 0.09)
    static let paper = Color(red: 1, green: 0.95, blue: 0.86)
    static let fox = Color(red: 0.93, green: 0.48, blue: 0.17)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.title.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(Self.fox).tracking(1)
            Text(model.text)
                .font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(Self.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if model.freeText {
                HStack(spacing: 6) {
                    TextField("Type here…", text: $model.typed)
                        .textFieldStyle(.plain).font(.system(size: 12, design: .rounded))
                        .padding(.horizontal, 7).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(.white))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Self.ink.opacity(0.35), lineWidth: 1))
                        .focused($focused)
                        .onSubmit(send)
                    PixelButton(title: "Send", primary: true, action: send)
                }
            }
            if !model.options.isEmpty {
                FlowButtons(options: model.options) { model.onAnswer?($0) }
            }
        }
        .padding(12)
        .frame(minWidth: 160, maxWidth: 300, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Self.paper))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Self.ink, lineWidth: 2))
        .padding(3)
        .onAppear { if model.freeText { focused = true } }
    }

    func send() {
        let t = model.typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        model.onAnswer?(t)
    }
}

struct FlowButtons: View {
    let options: [String]
    let pick: (String) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                PixelButton(title: o, primary: i == 0) { pick(o) }
            }
        }
    }
}

struct PixelButton: View {
    let title: String
    var primary = false
    var icon: Sprite?
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon { PixelIcon(sprite: icon, size: 14) }
                Text(title).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1).fixedSize()
            }
                .foregroundStyle(primary ? .white : BubbleView.ink)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(primary ? BubbleView.fox.opacity(hover ? 0.85 : 1) : Color.white.opacity(hover ? 0.7 : 1)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(BubbleView.ink, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Buttons in the bubble must work on the first click, even when the bubble isn't key yet.
final class FirstClickHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The bubble window. It can become key (for typing) without activating the app.
final class BubblePanel: NSPanel {
    let model = BubbleModel()
    private let host: FirstClickHostingView<BubbleView>

    init() {
        host = FirstClickHostingView(rootView: BubbleView(model: model))
        super.init(contentRect: CGRect(x: 0, y: 0, width: 220, height: 80), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        level = .floating + 1
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false; isReleasedWhenClosed = false
        contentView = host
    }
    override var canBecomeKey: Bool { true }

    func present(title: String, text: String, options: [String], freeText: Bool, onAnswer: @escaping (String) -> Void) {
        model.title = title; model.text = text; model.options = options; model.freeText = freeText; model.typed = ""
        model.onAnswer = onAnswer
        // Re-create the root so @FocusState and layout reset.
        host.rootView = BubbleView(model: model)
        host.layoutSubtreeIfNeeded()
        setContentSize(host.fittingSize)
        alphaValue = 0
        orderFrontRegardless()
        if freeText { makeKey() }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; animator().alphaValue = 1 }
    }

    func dismiss() {
        model.onAnswer = nil
        orderOut(nil)
    }

    /// Keeps the bubble above her head, inside the screen.
    func follow(head: CGPoint, screen: CGRect) {
        let s = frame.size
        var o = CGPoint(x: head.x - s.width / 2, y: head.y + 14)
        if o.y + s.height > screen.maxY - 4 { o.y = head.y - s.height - 110 }
        o.x = min(max(o.x, screen.minX + 4), screen.maxX - s.width - 4)
        o.y = min(max(o.y, screen.minY + 4), screen.maxY - s.height - 4)
        let r = CGPoint(x: o.x.rounded(), y: o.y.rounded())
        if frame.origin != r { setFrameOrigin(r) }
    }
}
