#if DEBUG
import AppKit

/// Lets a script drive a Debug build that runs with MENSOLA_DATA. Not part of release builds.
@MainActor enum DebugDriver {
    static func start() {
        guard let customData else { return }
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .keyDown]) { e in
            let hit = e.window?.contentView?.hitTest(e.locationInWindow); NSLog("event %d at %@ window %d hit %@", e.type.rawValue, "\(e.locationInWindow)", e.windowNumber, hit.map { String(describing: type(of: $0)).prefix(60).description } ?? "nil"); return e
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("app.mensola.debug"), object: nil, queue: .main) { n in
            let words = (n.object as? String ?? "").split(separator: " ").map(String.init)
            MainActor.assumeIsolated {
                let out = handle(words); try? out.write(toFile: customData + "/debug.txt", atomically: true, encoding: .utf8)
            }
        }
    }
    private static func handle(_ w: [String]) -> String {
        guard let bar = Shelf.shared.bars.values.first, let cmd = w.first else { return "no bar" }
        func id(_ type: String) -> String { store.profile.widgets.first { $0.type == type }?.id ?? "" }
        switch cmd {
        case "card": bar.showCard(id(w[1]))
        case "close": bar.closeCard()
        case "settings": SettingsWindow.show(w[1])
        case "toggle": Shelf.shared.toggle()
        case "profile": if let p = store.state.profiles.first(where: { $0.name == w[1] }) { store.update { $0.active = p.id } }
        case "edge": store.update { $0.edge = Edge(rawValue: w[1])! }
        case "align": store.update { $0.align = Align(rawValue: w[1])! }
        case "theme": store.update { $0.theme = w[1] }
        case "size": store.update { $0.size = Double(w[1])! }
        case "autohide": store.update { $0.autohide = w[1] == "on" }
        case "fullscreenhide": store.update { $0.fullscreenHide = w[1] == "on" }
        case "look": store.edit(id(w[1])) { $0.size = w[2] }
        case "arrange": store.arrange(id(w[1]), beside: id(w[2]), after: true)
        case "quit": NSApp.terminate(nil)
        default: break
        }
        return Diagnostics.text() + "\nopen: \(bar.open ?? "-") key: \(NSApp.keyWindow.map { "\($0.windowNumber)" } ?? "-") active: \(NSApp.isActive) focus: \(NSApp.keyWindow?.firstResponder.map { String(describing: type(of: $0)).prefix(40).description } ?? "-")"
    }
}
#endif
