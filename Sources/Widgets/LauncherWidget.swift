import AppKit
import SwiftUI

@MainActor enum AppIcons {
    private static var cache: [String: NSImage] = [:]
    static func of(_ path: String) -> NSImage { if let i = cache[path] { return i }; let i = NSWorkspace.shared.icon(forFile: path); i.size = NSSize(width: 128, height: 128); cache[path] = i; return i }
}
struct Shortcut: Equatable {
    var kind: String, target: String, name: String
    init(kind: String, target: String, name: String) { self.kind = kind; self.target = target; self.name = name }
    init?(_ j: JSON) { guard let t = j["target"].string else { return nil }; target = t; kind = j["kind"].string ?? "path"; name = j["name"].string ?? Day.appName(t) }
    var json: JSON { .object(["kind": .string(kind), "target": .string(target), "name": .string(name)]) }
}
struct ShortcutIcon: View {
    let item: Shortcut, size: CGFloat
    var body: some View {
        if item.kind == "url" {
            Text(item.name.prefix(1).uppercased()).font(.system(size: size * 0.45, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: size * 0.82, height: size * 0.82).background(LinearGradient(colors: [Theme.hex(0x3D9BFF), Theme.hex(0x0A6CFF)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: size * 0.185, style: .continuous)).frame(width: size, height: size)
        } else { Image(nsImage: AppIcons.of(item.target)).resizable().interpolation(.high).frame(width: size, height: size) }
    }
}
/// A row of app icons, shared by Launcher and Most used.
struct IconStrip: View {
    let items: [Shortcut], trailing: Bool
    @Environment(\.look) private var look
    var body: some View {
        let k = look.scale, s = (look.compact ? 38 : look.size == "wide" ? 56 : 50) * k
        let stack = look.side ? AnyLayout(VStackLayout(spacing: 6 * k)) : AnyLayout(HStackLayout(spacing: 6 * k))
        stack {
            ForEach(items, id: \.target) { LaunchIcon(item: $0, size: s) }
            if trailing { Image(systemName: "plus").font(.system(size: 13 * k, weight: .medium)).foregroundStyle(.primary.opacity(0.75)).frame(width: 22 * k, height: look.side ? 22 * k : s).accessibilityLabel("Edit launcher").accessibilityAddTraits(.isButton) }
        }
    }
}
private struct LaunchIcon: View {
    let item: Shortcut, size: CGFloat
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        // A tap gesture, not a button, so the tile can still be dragged by its icons.
        ShortcutIcon(item: item, size: size).contentShape(Rectangle()).scaleEffect(hover && !still ? 1.1 : 1).animation(.easeOut(duration: 0.14), value: hover)
            .onHover { hover = $0 }.onTapGesture(perform: open).help(item.name)
            .accessibilityElement().accessibilityLabel("Open \(item.name)").accessibilityAddTraits(.isButton).accessibilityAction(.default, open)
    }
    private func open() { Shelf.shared.bars.values.forEach { $0.closeCard() }; openTarget(item.target) }
}

@MainActor enum LauncherWidget {
    static let info = WidgetInfo(type: "launcher", name: "Launcher", about: "Apps, folders, files and web links", tone: 5, symbol: "square.grid.2x2", hasControls: true, bare: { _ in true },
        drop: { add($0, $1) }, face: { w, _ in AnyView(IconStrip(items: items(w), trailing: true)) }, card: { w, _ in AnyView(LauncherCard(item: w)) })
    static func items(_ w: WidgetItem) -> [Shortcut] { w.cfg["items"].array?.compactMap(Shortcut.init) ?? [] }
    static func save(_ id: String, _ list: [Shortcut]) { store.set(id, ["items": .array(list.map(\.json))]) }
    static func add(_ id: String, _ urls: [URL]) {
        guard let w = store.widget(id) else { return }; var list = items(w)
        for u in urls where !list.contains(where: { $0.target == u.path }) { list.append(Shortcut(kind: "path", target: u.path, name: Day.appName(u.path))) }
        save(id, list)
    }
}
private struct LauncherCard: View {
    let item: WidgetItem
    var body: some View {
        let list = LauncherWidget.items(item)
        Card {
            if list.isEmpty { Hint("Nothing pinned yet. You can also drop apps straight onto the bar.") }
            ForEach(Array(list.enumerated()), id: \.element.target) { i, x in
                HStack(spacing: 4) {
                    ShortcutIcon(item: x, size: 26).accessibilityHidden(true); Text(x.name).lineLimit(1).padding(.leading, 4); Spacer()
                    if i > 0 { IconButton("chevron.up", "Move \(x.name) earlier") { var l = list; l.swapAt(i, i - 1); LauncherWidget.save(item.id, l) } }
                    if i < list.count - 1 { IconButton("chevron.down", "Move \(x.name) later") { var l = list; l.swapAt(i, i + 1); LauncherWidget.save(item.id, l) } }
                    IconButton("xmark", "Remove \(x.name)") { LauncherWidget.save(item.id, list.filter { $0 != x }) }
                }
            }
            Button("Add apps, folders or files…", action: choose).buttonStyle(.borderedProminent)
            OneField("Web link", prompt: "https://", button: "Add", clears: true) { v in
                guard !v.isEmpty, let u = URL(string: v.contains("://") ? v : "https://" + v), let h = u.host, ["http", "https"].contains(u.scheme?.lowercased() ?? ""), !list.contains(where: { $0.target == u.absoluteString }) else { return }
                LauncherWidget.save(item.id, list + [Shortcut(kind: "url", target: u.absoluteString, name: h.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression))])
            }
        }
    }
    private func choose() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.allowsMultipleSelection = true; p.prompt = "Add"; p.message = "Add to the launcher"; p.directoryURL = URL(fileURLWithPath: "/Applications")
        let card = NSApp.keyWindow; Shelf.shared.hold += 1; NSApp.activate(ignoringOtherApps: true)
        if p.runModal() == .OK { LauncherWidget.add(item.id, p.urls) }
        Shelf.shared.hold -= 1; card?.makeKeyAndOrderFront(nil)
    }
}

@MainActor enum MostUsedWidget {
    static let info = WidgetInfo(type: "topapps", name: "Most used", about: "The apps you spend the most time in, ranked automatically", tone: 5, symbol: "star", hasControls: true, bare: { _ in !store.state.data.usage.values.allSatisfy(\.isEmpty) },
        face: { w, _ in
            let top = Usage.ranked(store.state.data.usage).prefix(count(w)).map { Shortcut(kind: "path", target: $0.path, name: Day.appName($0.path)) }
            return top.isEmpty ? AnyView(Group { TileIcon("star"); Sub("Learning your apps") }) : AnyView(IconStrip(items: top, trailing: false))
        }, card: { w, _ in AnyView(MostUsedCard(item: w)) })
    static func count(_ w: WidgetItem) -> Int { min(8, max(3, Int(w.cfg["count"].number ?? 5))) }
}
private struct MostUsedCard: View {
    let item: WidgetItem
    var body: some View {
        let r = Usage.ranked(store.state.data.usage).prefix(10), most = r.first?.seconds ?? 1
        Card {
            if r.isEmpty { Hint("Nothing yet. Keep working and your apps appear here within a minute.") }
            ForEach(r, id: \.path) { x in
                Button { openTarget(x.path) } label: {
                    HStack { Image(nsImage: AppIcons.of(x.path)).resizable().frame(width: 26, height: 26)
                        VStack(alignment: .leading, spacing: 4) { Text(Day.appName(x.path)).lineLimit(1); ProgressView(value: x.seconds, total: most).controlSize(.mini).accessibilityHidden(true) }
                        Text(Fmt.spent(x.seconds)).fontWeight(.semibold).monospacedDigit().frame(width: 58, alignment: .trailing) }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Picker("Show on the bar", selection: Binding(get: { MostUsedWidget.count(item) }, set: { store.set(item.id, ["count": .number(Double($0))]) })) { ForEach(3...8, id: \.self) { Text("\($0) apps").tag($0) } }
            Button("Start over") { Background.shared.clearUsage() }
            Hint("Counts the app in front while you are at the Mac. Covers the last 7 days and stays on this Mac.")
        }
    }
}
