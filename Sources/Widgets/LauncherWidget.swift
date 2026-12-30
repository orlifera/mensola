import AppKit
import SwiftUI

@MainActor enum AppIcons {
    private static var cache: [String: NSImage] = [:]
    static func of(_ path: String) -> NSImage { if let i = cache[path] { return i }; let i = NSWorkspace.shared.icon(forFile: path); i.size = NSSize(width: 128, height: 128); cache[path] = i; return i }
}
/// Pictures chosen for web links. Copied and shrunk, so the original can be moved or deleted.
@MainActor enum LinkIcons {
    private static let folder = dataFolder.appendingPathComponent("icons", isDirectory: true)
    private static var cache: [String: NSImage] = [:]
    static func of(_ name: String) -> NSImage? { if let i = cache[name] { return i }; let i = NSImage(contentsOf: folder.appendingPathComponent(name)); cache[name] = i; return i }
    /// The name to keep with the link, or nothing if the file is not a picture or cannot be saved.
    static func add(_ url: URL) -> String? {
        guard let i = NSImage(contentsOf: url), i.size.width > 0, i.size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 256, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        let k = 256 / max(i.size.width, i.size.height), w = i.size.width * k, h = i.size.height * k
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); NSGraphicsContext.current?.imageInterpolation = .high
        i.draw(in: CGRect(x: (256 - w) / 2, y: (256 - h) / 2, width: w, height: h)); NSGraphicsContext.restoreGraphicsState()
        let name = UUID().uuidString + ".png"
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); guard let d = rep.representation(using: .png, properties: [:]) else { return nil }; try d.write(to: folder.appendingPathComponent(name), options: .atomic); return name } catch { return nil }
    }
    static func remove(_ name: String?) { guard let name else { return }; cache[name] = nil; try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
}
struct Shortcut: Equatable {
    var kind: String, target: String, name: String
    /// A picture in `LinkIcons`, for web links only.
    var icon: String?
    init(kind: String, target: String, name: String) { self.kind = kind; self.target = target; self.name = name }
    init?(_ j: JSON) { guard let t = j["target"].string else { return nil }; target = t; kind = j["kind"].string ?? "path"; name = j["name"].string ?? Day.appName(t); icon = j["icon"].string.map { ($0 as NSString).lastPathComponent } }
    var json: JSON { var o: [String: JSON] = ["kind": .string(kind), "target": .string(target), "name": .string(name)]; if let icon { o["icon"] = .string(icon) }; return .object(o) }
}
struct ShortcutIcon: View {
    let item: Shortcut, size: CGFloat
    var body: some View {
        if item.kind == "url", let i = item.icon.flatMap(LinkIcons.of) {
            Image(nsImage: i).resizable().interpolation(.high).frame(width: size * 0.82, height: size * 0.82).clipShape(RoundedRectangle(cornerRadius: size * 0.185, style: .continuous)).frame(width: size, height: size)
        } else if item.kind == "url" {
            Text(item.name.prefix(1).uppercased()).font(.system(size: size * 0.45, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: size * 0.82, height: size * 0.82).background(LinearGradient(colors: [Theme.hex(0x3D9BFF), Theme.hex(0x0A6CFF)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: size * 0.185, style: .continuous)).frame(width: size, height: size)
        } else { Image(nsImage: AppIcons.of(item.target)).resizable().interpolation(.high).frame(width: size, height: size) }
    }
}
/// A row of app icons, shared by Launcher and Most used.
struct IconStrip: View {
    let items: [Shortcut]
    @Environment(\.look) private var look
    var body: some View {
        let k = look.scale, s = (look.compact ? 38 : look.size == "wide" ? 56 : 50) * k
        let stack = look.side ? AnyLayout(VStackLayout(spacing: 6 * k)) : AnyLayout(HStackLayout(spacing: 6 * k))
        stack {
            ForEach(items, id: \.target) { LaunchIcon(item: $0, size: s) }
        }
    }
}
private struct LaunchIcon: View {
    let item: Shortcut, size: CGFloat
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ShortcutIcon(item: item, size: size).contentShape(Rectangle()).scaleEffect(hover && !still ? 1.1 : 1).animation(.easeOut(duration: 0.14), value: hover)
            .onHover { hover = $0 }.onTapGesture(perform: open).help(item.name)
            .accessibilityElement().accessibilityLabel("Open \(item.name)").accessibilityAddTraits(.isButton).accessibilityAction(.default, open)
    }
    private func open() { if EditMode.shared.on { return }; Shelf.shared.bars.values.forEach { $0.closeCard() }; openTarget(item.target) }
}

@MainActor enum LauncherWidget {
    static let info = WidgetInfo(type: "launcher", name: "Launcher", about: "Apps, folders, files and web links", tone: 5, symbol: "square.grid.2x2", noCard: true, hasControls: true, bare: { _ in true },
        edit: { SettingsWindow.editLauncher($0) }, face: { w, _ in let l = items(w); return l.isEmpty ? AnyView(EmptyLauncher(id: w.id)) : AnyView(IconStrip(items: l)) })
    static func items(_ w: WidgetItem) -> [Shortcut] { w.cfg["items"].array?.compactMap(Shortcut.init) ?? [] }
    static func save(_ id: String, _ list: [Shortcut]) { store.set(id, ["items": .array(list.map(\.json))]) }
    /// Gives a link another picture, or its letter back.
    static func setIcon(_ id: String, _ target: String, _ icon: String?) {
        guard let w = store.widget(id) else { return }; var list = items(w)
        guard let i = list.firstIndex(where: { $0.target == target }) else { return }
        let old = list[i].icon; list[i].icon = icon; save(id, list); LinkIcons.remove(old)
    }
    static func add(_ id: String, _ urls: [URL]) {
        guard let w = store.widget(id) else { return }; var list = items(w)
        for u in urls where !list.contains(where: { $0.target == u.path }) { list.append(Shortcut(kind: "path", target: u.path, name: Day.appName(u.path))) }
        save(id, list)
    }
}
private struct EmptyLauncher: View {
    let id: String
    @Environment(\.look) private var look
    var body: some View {
        Button { SettingsWindow.editLauncher(id) } label: { Label("Add apps", systemImage: "plus").font(.system(size: 13 * look.scale)).padding(.horizontal, 6 * look.scale).frame(height: 50 * look.scale).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}
/// An open sheet normally stops the app from quitting, and the Mac from logging out. Everything here is saved as you go, so it need not.
private struct LetsQuit: NSViewRepresentable {
    final class V: NSView { override func viewDidMoveToWindow() { window?.preventsApplicationTerminationWhenModal = false } }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
}
/// The launcher's contents, in a sheet over the settings.
struct LauncherEditor: View {
    let id: String, done: () -> Void
    @State private var note = ""
    var body: some View {
        let list = store.widget(id).map(LauncherWidget.items) ?? []
        VStack(alignment: .leading, spacing: 12) {
            Text("Launcher").font(.headline).accessibilityAddTraits(.isHeader)
            if list.isEmpty { Hint("Nothing here yet. Add apps, folders, files or web links.") }
            else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(Array(list.enumerated()), id: \.element.target) { i, x in
                            HStack(spacing: 4) {
                                ShortcutIcon(item: x, size: 26).accessibilityHidden(true); Text(x.name).lineLimit(1).padding(.leading, 4); Spacer()
                                if x.kind == "url" {
                                    if x.icon != nil { IconButton("arrow.uturn.backward", "Use the letter for \(x.name)") { note = ""; LauncherWidget.setIcon(id, x.target, nil) } }
                                    IconButton("photo", "Change the icon of \(x.name)") { chooseIcon(x) }
                                }
                                if i > 0 { IconButton("chevron.up", "Move \(x.name) earlier") { var l = list; l.swapAt(i, i - 1); LauncherWidget.save(id, l) } }
                                if i < list.count - 1 { IconButton("chevron.down", "Move \(x.name) later") { var l = list; l.swapAt(i, i + 1); LauncherWidget.save(id, l) } }
                                IconButton("xmark", "Remove \(x.name)") { LauncherWidget.save(id, list.filter { $0 != x }); LinkIcons.remove(x.icon) }
                            }.frame(height: 28)
                        }
                    }
                }.frame(height: min(320, CGFloat(list.count) * 32 - 4)).scrollBounceBehavior(.basedOnSize)
            }
            if !note.isEmpty { Hint(note) }
            Button("Add apps, folders or files…", action: choose)
            OneField("Web link", prompt: "https://", button: "Add", clears: true) { v in
                guard !v.isEmpty, let u = URL(string: v.contains("://") ? v : "https://" + v), let h = u.host, ["http", "https"].contains(u.scheme?.lowercased() ?? ""), !list.contains(where: { $0.target == u.absoluteString }) else { return }
                LauncherWidget.save(id, list + [Shortcut(kind: "url", target: u.absoluteString, name: h.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression))])
            }
            HStack { Spacer(); Button("Done", action: done).keyboardShortcut(.cancelAction) }
        }.padding(20).frame(width: 400).background(LetsQuit())
    }
    private func chooseIcon(_ x: Shortcut) {
        let p = NSOpenPanel(); p.allowedContentTypes = [.image]; p.prompt = "Use"; p.message = "Choose an icon for \(x.name)"
        guard p.runModal() == .OK, let u = p.url else { return }
        if let icon = LinkIcons.add(u) { note = ""; LauncherWidget.setIcon(id, x.target, icon) } else { note = "That picture could not be used. Try a PNG or JPEG." }
    }
    private func choose() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.allowsMultipleSelection = true; p.prompt = "Add"; p.message = "Add to the launcher"; p.directoryURL = URL(fileURLWithPath: "/Applications")
        if p.runModal() == .OK { LauncherWidget.add(id, p.urls) }
    }
}

@MainActor enum MostUsedWidget {
    static let info = WidgetInfo(type: "topapps", name: "Most used", about: "The apps you spend the most time in, ranked automatically", tone: 5, symbol: "star", hasControls: true, bare: { _ in !store.state.data.usage.values.allSatisfy(\.isEmpty) },
        face: { w, _ in
            let top = Usage.ranked(store.state.data.usage).prefix(count(w)).map { Shortcut(kind: "path", target: $0.path, name: Day.appName($0.path)) }
            return top.isEmpty ? AnyView(Group { TileIcon("star"); Sub("Learning your apps") }) : AnyView(IconStrip(items: top))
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
