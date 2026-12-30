import AppKit
import SwiftUI

/// The card that opens from a tile. Closes on Escape, a click elsewhere, or when it loses focus.
@MainActor final class CardController: NSObject, NSWindowDelegate {
    static let width: CGFloat = 312, maxHeight: CGFloat = 500
    let panel = FloatingPanel(takesKeys: true)
    private weak var bar: BarController?
    private let id: String
    private var height: CGFloat = 0, monitors: [Any] = []

    init(bar: BarController, id: String, info: WidgetInfo) {
        self.bar = bar; self.id = id; super.init()
        panel.setAccessibilityLabel(info.name); panel.delegate = self; panel.appearance = Theme.appearance; panel.round(18)
        panel.setFrame(CGRect(x: 0, y: 0, width: Self.width, height: 300), display: false)
        panel.host(CardView(id: id, info: info, close: { [weak bar] in bar?.closeCard() }, resized: { [weak self] in self?.resized($0) }))
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak bar] _ in MainActor.assumeIsolated { if Shelf.shared.hold == 0 { bar?.closeCard() } } }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self, weak bar] e in
            let code = e.keyCode, window = e.windowNumber
            let used = MainActor.assumeIsolated {
                guard code == 53, let self, window == self.panel.windowNumber, (self.panel.firstResponder as? NSTextView)?.hasMarkedText() != true else { return false }
                bar?.closeCard(); return true
            }
            return used ? nil : e
        }) { monitors.append(m) }
    }
    private func resized(_ h: CGFloat) {
        guard h > 0, h != height else { return }
        let first = height == 0; height = h
        afterLayout { [weak self] in
            guard let self, self.panel.delegate != nil else { return } // closed in the meantime
            self.place(); if first { self.panel.makeKeyAndOrderFront(nil); DispatchQueue.main.async { [weak self] in self?.focusFirstField() } }
        }
    }
    /// Puts the cursor in the first text field. SwiftUI's own focus is set too early, before the panel can take keys.
    private func focusFirstField() {
        func find(_ v: NSView) -> NSView? {
            if let t = v as? NSTextField, t.isEditable, !t.isHidden { return t }
            if let t = v as? NSTextView, t.isEditable { return t }
            for s in v.subviews { if let f = find(s) { return f } }
            return nil
        }
        if let v = panel.contentView.flatMap(find) { panel.makeFirstResponder(v) }
    }
    func place() {
        guard height > 0, let bar, let s = bar.screen else { return }
        panel.setFrame(Placement.card(CGSize(width: Self.width, height: height), tile: bar.tileRect(id), bar: bar.panel.frame, in: s.visibleFrame, edge: store.state.edge), display: true)
    }
    func windowDidResignKey(_ n: Notification) {
        // Menus and pickers inside the card take the key status for a moment.
        DispatchQueue.main.async { [weak self] in
            guard let self, Shelf.shared.hold == 0, !self.panel.isKeyWindow, NSApp.keyWindow?.parent !== self.panel else { return }
            self.bar?.closeCard()
        }
    }
    func close() { monitors.forEach(NSEvent.removeMonitor); monitors = []; panel.delegate = nil; panel.orderOut(nil) }
}

struct CardView: View {
    let id: String, info: WidgetInfo, close: () -> Void, resized: (CGFloat) -> Void
    @State private var body1: CGFloat = 0
    @Environment(\.colorScheme) private var scheme
    private let header: CGFloat = 42

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: info.symbol).foregroundStyle(Theme.tone(info.tone, scheme, theme: "system").accent).accessibilityHidden(true)
                Text(info.name).font(.system(size: 15, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer(); IconButton("xmark", "Close", action: close)
            }.padding(.leading, 14).padding(.trailing, 8).frame(height: header - 1)
            Divider()
            ScrollView {
                Ticking(every: store.widget(id).flatMap(info.tick)) { now in
                    if let w = store.widget(id) { info.card(w, now) }
                }
                .frame(width: CardController.width - 28, alignment: .leading).padding(14)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { body1 = $0; resized(min(CardController.maxHeight, $0 + header)) }
            }.scrollBounceBehavior(.basedOnSize)
        }
        .font(.system(size: 13)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .circular).strokeBorder(.primary.opacity(Theme.hairline)).allowsHitTesting(false))
        .environment(\.closeCard, close).environment(\.locale, Fmt.locale)
    }
}
private struct CloseKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues { var closeCard: () -> Void { get { self[CloseKey.self] } set { self[CloseKey.self] = newValue } } }

/// Redraws its content on a schedule, aligned to whole minutes or seconds, or never.
struct Ticking<C: View>: View {
    let every: TimeInterval?; @ViewBuilder let content: (Date) -> C
    var body: some View { if let every { Beating(beat: Beat.every(every), content: content) } else { content(rightNow) } }
}
private struct Beating<C: View>: View {
    let beat: Beat, content: (Date) -> C
    var body: some View { let _ = beat.count; content(rightNow) }
}
