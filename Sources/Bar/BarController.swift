import AppKit
import SwiftUI

/// A borderless panel that never takes focus from the app in front.
final class FloatingPanel: NSPanel {
    private let takesKeys: Bool
    /// The bar is: it stands still while macOS slides from one desktop to the next. A card is not, and goes with its desktop.
    var pinned = false
    /// Liquid Glass on macOS 26 and later, the classic blur before that.
    private let surface: NSView
    init(takesKeys: Bool) {
        self.takesKeys = takesKeys
        if #available(macOS 26, *) { surface = NSGlassEffectView() }
        else { let b = NSVisualEffectView(); b.material = .popover; b.blendingMode = .behindWindow; b.state = .active; surface = b }
        super.init(contentRect: CGRect(x: 0, y: 0, width: 400, height: 90), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating; isFloatingPanel = true; hidesOnDeactivate = false; becomesKeyOnlyIfNeeded = !takesKeys
        joinSpaces()
        backgroundColor = .clear; isOpaque = false; hasShadow = false; isReleasedWhenClosed = false; animationBehavior = .none; isMovable = false
        // The glass casts a shadow that the window would cut off square, so it is clipped to the rounded shape.
        let clip = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 90)); clip.wantsLayer = true; clip.layer?.masksToBounds = true
        surface.frame = clip.bounds; surface.autoresizingMask = [.width, .height]; clip.addSubview(surface); contentView = clip
    }
    /// On every Space. macOS keeps `.fullScreenNone` windows off full screen Spaces by itself.
    func joinSpaces() {
        let b: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, store.state.fullscreenHide ? .fullScreenNone : .fullScreenAuxiliary]
        if collectionBehavior != b { collectionBehavior = b; if pinned { FixedSpace.pin(self) } }
    }
    override var canBecomeKey: Bool { takesKeys }
    /// Makes the right-click menu for a point in the window.
    var makeMenu: ((CGPoint) -> NSMenu)?
    override func sendEvent(_ e: NSEvent) {
        guard let makeMenu, let v = contentView, e.type == .rightMouseDown || e.type == .leftMouseDown && e.modifierFlags.contains(.control) else { super.sendEvent(e); return }
        Shelf.shared.hold += 1; NSMenu.popUpContextMenu(makeMenu(e.locationInWindow), with: e, for: v); Shelf.shared.hold -= 1; Shelf.shared.pointerMoved()
    }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }

    func host<V: View>(_ view: V) {
        let h = FirstClickView(rootView: view); h.sizingOptions = []; h.frame = surface.bounds; h.autoresizingMask = [.width, .height]
        if #available(macOS 26, *), let g = surface as? NSGlassEffectView { g.contentView = h } else { surface.addSubview(h) }
    }
    func round(_ r: CGFloat) {
        if #available(macOS 26, *), let g = surface as? NSGlassEffectView { g.cornerRadius = r; contentView?.layer?.cornerRadius = r; return }
        guard let blur = surface as? NSVisualEffectView, blur.maskImage?.capInsets.top != r else { return }
        let i = NSImage(size: CGSize(width: r * 2 + 1, height: r * 2 + 1), flipped: false) { NSColor.black.setFill(); NSBezierPath(roundedRect: $0, xRadius: r, yRadius: r).fill(); return true }
        i.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r); i.resizingMode = .stretch; blur.maskImage = i
    }
}
/// SwiftUI reports a new size in the middle of the window's layout pass. Resizing the window right there can leave
/// its content at another width than the window (cut corners, a bar that scrolls), so do it once the pass is over.
@MainActor func afterLayout(_ work: @escaping @MainActor () -> Void) { RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated(work) } }
/// Reacts to the first click even though the app is not active.
private final class FirstClickView<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }

@MainActor @Observable final class BarController {
    /// The widget whose card is open.
    private(set) var open: String?
    @ObservationIgnored let display: CGDirectDisplayID
    @ObservationIgnored let panel = FloatingPanel(takesKeys: false)
    @ObservationIgnored var away = false { didSet { if away != oldValue { apply() } } }
    @ObservationIgnored var tiles: [String: CGRect] = [:]
    @ObservationIgnored private(set) var size = CGSize.zero
    @ObservationIgnored private var card: CardController?
    @ObservationIgnored private var leaving: Timer?
    @ObservationIgnored private var onScreen = false

    init(display: CGDirectDisplayID) { self.display = display; panel.setAccessibilityLabel("Mensola"); panel.host(BarView(bar: self))
        panel.makeMenu = { [weak self] p in
            guard let self else { return NSMenu() }; self.closeCard()
            let q = CGPoint(x: p.x, y: self.panel.frame.height - p.y); return BarMenu.make(for: store.drawn.first { self.tiles[$0]?.contains(q) == true })
        }
        place()
    }
    func destroy() { closeCard(); leaving?.invalidate(); panel.orderOut(nil) }

    var screen: NSScreen? { NSScreen.screens.first { $0.id == display } }
    private var home: CGRect? { screen.map { Placement.bar(size, in: $0.visibleFrame, edge: store.state.edge, align: store.state.align) } }

    func resized(_ s: CGSize) { if s != size { size = s; afterLayout { [weak self] in self?.place() } } }
    func place() {
        guard size.width > 0, let home, let screen else { return }
        panel.appearance = Theme.appearance; panel.round(Theme.barRadius * store.state.size)
        panel.setFrame(away ? Placement.away(home, screen: screen.frame, edge: store.state.edge) : home, display: true)
        card?.place(); apply()
    }
    func apply() {
        guard size.width > 0, let home, let screen else { return }
        panel.joinSpaces()
        let show = !Shelf.shared.hidden && !away; guard show != onScreen else { return }; onScreen = show
        if !show { closeCard() }
        let off = Placement.away(home, screen: screen.frame, edge: store.state.edge), slide = store.state.autohide && !Shelf.shared.hidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if show {
            if slide { panel.setFrame(off, display: false) }
            panel.alphaValue = 1; panel.orderFrontRegardless(); panel.pinned = true; FixedSpace.pin(panel)
            if slide { move(to: home) } else { panel.setFrame(home, display: true) }
        } else if slide { move(to: off) { [weak self] in if self?.onScreen == false { self?.panel.orderOut(nil) } } }
        else { panel.orderOut(nil) }
    }
    private func move(to r: CGRect, then: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.22; c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); panel.animator().setFrame(r, display: true) }, completionHandler: { MainActor.assumeIsolated { then?() } })
    }

    func pointer(at p: CGPoint) {
        guard let home, let screen else { return }
        let edge = store.state.edge
        if away { if Placement.touches(p, bar: home, screen: screen.frame, edge: edge) { away = false }; return }
        // The strip between the bar and the screen edge counts as inside.
        let reach = home.union(Placement.away(home, screen: screen.frame, edge: edge)).insetBy(dx: -4, dy: -4)
        if open != nil || Shelf.shared.hold > 0 || EditMode.shared.on || reach.contains(p) { leaving?.invalidate(); leaving = nil }
        else if leaving == nil {
            leaving = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.leaving = nil; if self?.open == nil, !EditMode.shared.on, store.state.autohide { self?.away = true } } }
        }
    }

    // MARK: Card

    func toggleCard(_ id: String) { if EditMode.shared.on { return }; if open == id { closeCard() } else { showCard(id) } }
    func showCard(_ id: String) {
        guard let w = store.widget(id), let info = Widgets.info(w.type), !info.noCard else { closeCard(); return }
        for b in Shelf.shared.bars.values { b.closeCard() }
        open = id; card = CardController(bar: self, id: id, info: info)
    }
    func closeCard() { guard let c = card else { return }; card = nil; open = nil; c.close(); Shelf.shared.pointerMoved() }
    /// Where a tile is on the screen.
    func tileRect(_ id: String) -> CGRect {
        guard let t = tiles[id] else { return panel.frame }
        return CGRect(x: panel.frame.minX + t.minX, y: panel.frame.maxY - t.maxY, width: t.width, height: t.height)
    }
}
