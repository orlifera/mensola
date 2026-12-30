#if DEBUG
import AppKit

/// Lets a script drive a Debug build that runs with MENSOLA_DATA. Not part of release builds.
@MainActor enum DebugDriver {
    static func start() {
        guard let customData else { return }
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
        case "editbar": EditMode.shared.set(w[1] == "on")
        case "launcher": SettingsWindow.editLauncher(id("launcher"))
        case "linkicon": LauncherWidget.setIcon(id("launcher"), w[1], w.count > 2 ? LinkIcons.add(URL(fileURLWithPath: w[2])) : nil)
        case "menu": return BarMenu.make(for: id(w[1])).items.map(\.title).joined(separator: "|")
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
        case "remove": store.remove(id(w[1]))
        case "sample": GitHubModel.shared.showSample()
        case "code": do { return "added " + (try PrivateWidgets.shared.add(w[1])).name } catch { return Problem.say(error) }
        case "uncode": PrivateWidgets.shared.remove(w[1])
        case "settingssize": NSApp.windows.first { $0.title == "Mensola settings" || $0.styleMask.contains(.titled) }?.setContentSize(CGSize(width: Double(w[1])!, height: Double(w[2])!))
        case "add": store.update { s in if let i = s.profiles.firstIndex(where: { $0.id == s.active }) { s.profiles[i].widgets.append(WidgetItem(w[1])) } }
        case "arrange": store.arrange(id(w[1]), beside: id(w[2]), after: true)
        case "resizecheck": // changes the tiles and lays out at once, 40 times; the content must stay as wide as the window
            Task { @MainActor in
                func scroll(_ v: NSView) -> NSView? { v is NSScrollView ? v : v.subviews.lazy.compactMap(scroll).first }
                var bad = 0
                for i in 0..<40 {
                    if i % 2 == 0 { store.update { $0.profiles[$0.profileIndex].widgets.append(WidgetItem("water")) } } else if let x = store.profile.widgets.last { store.remove(x.id) }
                    bar.panel.displayIfNeeded(); bar.panel.layoutIfNeeded(); try? await Task.sleep(for: .seconds(0.1))
                    if bar.panel.contentView.flatMap(scroll)?.frame.width != bar.panel.frame.width { bad += 1 }
                }
                try? "\(bad) bad of 40".write(toFile: customData! + "/resizecheck.txt", atomically: true, encoding: .utf8)
            }
        case "views":
            var out = ["window \(bar.panel.frame)"]
            func walk(_ v: NSView, _ d: Int) {
                if d < 9 { out.append(String(repeating: " ", count: d) + "\(type(of: v))".prefix(44) + " \(v.frame) tr=\(v.translatesAutoresizingMaskIntoConstraints)" + ((v as? NSScrollView).map { " clip=\($0.contentView.bounds) doc=\($0.documentView?.frame ?? .zero)" } ?? "")); v.subviews.prefix(4).forEach { walk($0, d + 1) } }
            }
            if let v = bar.panel.contentView { walk(v, 0) }
            return out.joined(separator: "\n")
        case "quit": NSApp.terminate(nil)
        default: break
        }
        return Diagnostics.text() + "\nopen: \(bar.open ?? "-") key: \(NSApp.keyWindow.map { "\($0.windowNumber)" } ?? "-") active: \(NSApp.isActive) focus: \(NSApp.keyWindow?.firstResponder.map { String(describing: type(of: $0)).prefix(40).description } ?? "-")"
    }
}
#endif
