import AppKit

/// The right-click menu. Native, so the bar knows when it is open and does not slide away under it.
@MainActor enum BarMenu {
    private final class Item: NSMenuItem {
        private let go: () -> Void
        init(_ title: String, on: Bool = false, enabled: Bool = true, _ go: @escaping () -> Void) {
            self.go = go; super.init(title: title, action: #selector(run), keyEquivalent: ""); target = self; state = on ? .on : .off; isEnabled = enabled
        }
        required init(coder: NSCoder) { fatalError("not used") }
        @objc private func run() { go() }
    }
    static func make(for id: String?) -> NSMenu {
        let m = NSMenu(); m.autoenablesItems = false
        if let id, let w = store.widget(id), let info = Widgets.info(w.type) {
            if let edit = info.edit { m.addItem(Item("Edit apps…") { edit(id) }) }
            if EditMode.shared.on {
                let ids = store.drawn, i = ids.firstIndex(of: id) ?? 0
                m.addItem(Item("Move back", enabled: i > 0) { store.step(id, -1) }); m.addItem(Item("Move forward", enabled: i < ids.count - 1) { store.step(id, 1) })
            }
            if !info.noSize {
                let sizes = NSMenu(); for (v, t) in [("compact", "Compact"), ("regular", "Regular"), ("wide", "Wide")] { sizes.addItem(Item(t, on: (w.size ?? "regular") == v) { store.edit(id) { $0.size = v } }) }
                let s = NSMenuItem(title: "Size", action: nil, keyEquivalent: ""); s.submenu = sizes; m.addItem(s)
            }
            m.addItem(Item("Remove from bar") { store.remove(id) }); m.addItem(.separator())
        }
        let editing = EditMode.shared.on
        m.addItem(Item(editing ? "Done editing" : "Edit bar") { EditMode.shared.set(!editing) }); m.addItem(Item("Add widgets…") { SettingsWindow.show("Widgets") }); m.addItem(Item("Hide bar") { Shelf.shared.toggle() }); m.addItem(Item("Quit Mensola") { NSApp.terminate(nil) })
        return m
    }
}
@MainActor extension Store {
    /// The tiles on the bar, in order, without any this version cannot draw.
    var drawn: [String] { profile.widgets.filter { Widgets.info($0.type) != nil }.map(\.id) }
    func step(_ id: String, _ n: Int) { let d = drawn; if let i = d.firstIndex(of: id), d.indices.contains(i + n) { arrange(id, beside: d[i + n], after: n > 0) } }
}
