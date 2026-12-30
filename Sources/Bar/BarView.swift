import SwiftUI
import UniformTypeIdentifiers

extension UTType { static let tile = UTType(exportedAs: "app.mensola.tile") }

/// What a tile face needs to know to draw itself.
struct TileLook { var scale: CGFloat = 1, side = false, size = "regular", tone = Tone(fill: .clear, text: .primary, accent: .blue); var compact: Bool { size == "compact" } }
private struct LookKey: EnvironmentKey { static let defaultValue = TileLook() }
extension EnvironmentValues { var look: TileLook { get { self[LookKey.self] } set { self[LookKey.self] = newValue } } }

struct BarView: View {
    let bar: BarController
    var body: some View {
        let s = store.state, k = s.size, side = s.edge.isSide, items = s.profile.widgets.filter { Widgets.info($0.type) != nil }
        let stack = side ? AnyLayout(VStackLayout(spacing: 6 * k)) : AnyLayout(HStackLayout(spacing: 6 * k))
        ScrollView(side ? .vertical : .horizontal, showsIndicators: false) {
            stack {
                ForEach(items) { TileView(item: $0, bar: bar) }
                if items.isEmpty { Button { SettingsWindow.show() } label: { Label("Add widgets", systemImage: "plus").font(.system(size: 13 * k)).padding(.horizontal, 14 * k).frame(height: 66 * k) }.buttonStyle(.plain) }
                if EditMode.shared.on {
                    Button { EditMode.shared.set(false) } label: {
                        Text("Done").font(.system(size: 13 * k, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 14 * k).padding(.vertical, 7 * k).background(Color.accentColor, in: Capsule())
                            .frame(width: side ? 100 * k : nil, height: side ? 44 * k : 66 * k).padding(.horizontal, side ? 0 : 4 * k).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Done editing")
                }
            }
            .padding(6 * k).fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { bar.resized($0) }
        }
        .scrollBounceBehavior(.basedOnSize, axes: side ? .vertical : .horizontal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(RoundedRectangle(cornerRadius: Theme.barRadius * k, style: .circular).strokeBorder(.primary.opacity(Theme.hairline)).allowsHitTesting(false))
        .contentShape(Rectangle()).onTapGesture { bar.closeCard() }
        .environment(\.locale, Fmt.locale)
    }
}
struct TileView: View {
    let item: WidgetItem, bar: BarController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var hover = false
    @State private var after: Bool?
    @State private var fileOver = false
    @State private var size = CGSize.zero

    /// Nothing for the moment between a private widget's code being removed and the bar being rebuilt.
    var body: some View { if let info = Widgets.info(item.type) { tile(info) } }
    @ViewBuilder private func tile(_ info: WidgetInfo) -> some View {
        let s = store.state, k = s.size, side = s.edge.isSide, tone = Theme.tone(info.tone, scheme)
        let look = TileLook(scale: k, side: side, size: item.size ?? "regular", tone: tone), bare = info.bare(item), editing = EditMode.shared.on
        Group {
            if info.type == "divider" {
                Capsule().fill(.primary.opacity(0.3)).frame(width: side ? 68 * k : 1, height: side ? 1 : 45 * k).frame(width: side ? 100 * k : 7 * k, height: side ? 7 * k : 66 * k)
                    .accessibilityElement().accessibilityLabel("Divider")
            } else {
                Ticking(every: info.tick(item)) { now in face(info, look, bare, now) }
            }
        }
        .allowsHitTesting(!editing)
        .contentShape(Rectangle())
        .overlay { if editing { RoundedRectangle(cornerRadius: (info.type == "divider" ? 3 : 15) * k, style: .continuous).strokeBorder(.primary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3])).allowsHitTesting(false) } }
        .scaleEffect(still || editing || bare || info.noCard ? 1 : bar.open == item.id ? 0.97 : hover ? 1.03 : 1).animation(.easeOut(duration: 0.16), value: hover)
        .overlay { if fileOver { RoundedRectangle(cornerRadius: 15 * k, style: .continuous).strokeBorder(tone.accent, style: StrokeStyle(lineWidth: 2, dash: [5])) } }
        .overlay(alignment: side ? (after == true ? .bottom : .top) : (after == true ? .trailing : .leading)) {
            if let after { Capsule().fill(Color.accentColor).frame(width: side ? nil : 3, height: side ? 3 : nil).offset(x: side ? 0 : (after ? 4.5 : -4.5) * k, y: side ? (after ? 4.5 : -4.5) * k : 0) }
        }
        .onHover { hover = $0 }
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { bar.tiles[item.id] = $0; size = $0.size }
        .modifier(TileDrag(id: item.id, on: editing))
        .onDrop(of: [.tile, .fileURL], delegate: TileDrop(item: item, info: info, side: side, size: size, after: $after, fileOver: $fileOver))
        .onTapGesture { bar.toggleCard(item.id) }
        .help(info.bare(item) ? "" : info.name)
        .accessibilityActions { if editing { Button("Move back") { store.step(item.id, -1) }; Button("Move forward") { store.step(item.id, 1) } } }
        .accessibilityAction(named: "Remove from bar") { store.remove(item.id) }
    }

    @ViewBuilder private func face(_ info: WidgetInfo, _ look: TileLook, _ bare: Bool, _ now: Date) -> some View {
        let k = look.scale, wide = look.size == "wide"
        let content = VStack(alignment: .leading, spacing: 2 * k) {
            if !bare { Color.clear.frame(width: 0, height: 0).accessibilityElement().accessibilityLabel(info.name) }
            info.face(item, now)
        }
        .lineLimit(1).foregroundStyle(look.tone.text).environment(\.look, look)
        if bare {
            content.foregroundStyle(.primary).padding(look.side ? .vertical : .horizontal, 3 * k).frame(width: look.side ? 100 * k : nil, height: look.side ? nil : 66 * k)
                .accessibilityElement(children: .contain).accessibilityLabel(info.name).accessibilityAction(named: "Edit") { if let edit = info.edit { edit(item.id) } else { bar.toggleCard(item.id) } }
        } else {
            let tile = Group {
                if look.side { content.padding(.horizontal, 11 * k).padding(.vertical, 8 * k).frame(width: 100 * k, alignment: .leading).frame(minHeight: 56 * k, alignment: .bottomLeading) }
                else {
                    ClampWidth(max: wide ? 260 * k : info.type == "media" ? 250 * k : 155 * k) {
                        content.padding(.horizontal, (look.compact ? 9 : 11) * k).padding(.vertical, 8 * k).frame(maxHeight: .infinity, alignment: look.compact ? .leading : .bottomLeading)
                    }.frame(height: 66 * k)
                }
            }
            .background { ZStack(alignment: .bottom) {
                look.tone.fill
                if let f = info.fill(now) { GeometryReader { g in look.tone.accent.opacity(0.26).frame(height: g.size.height * min(1, max(0, f))).frame(maxHeight: .infinity, alignment: .bottom) } }
            } }
            .clipShape(RoundedRectangle(cornerRadius: 15 * k, style: .continuous))
            if info.hasControls { tile.accessibilityElement(children: .contain).accessibilityAction(named: "Open") { bar.toggleCard(item.id) } }
            else { tile.accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { bar.toggleCard(item.id) } }
        }
    }
}
struct SizePicker: View {
    let item: WidgetItem
    var body: some View {
        Picker("Size", selection: Binding(get: { store.widget(item.id)?.size ?? "regular" }, set: { v in store.edit(item.id) { $0.size = v } })) { Text("Compact").tag("compact"); Text("Regular").tag("regular"); Text("Wide").tag("wide") }
    }
}

/// Lets a tile be picked up, in edit mode only. Left off otherwise: an empty drag would still lift a picture of the tile.
private struct TileDrag: ViewModifier {
    let id: String, on: Bool
    func body(content: Content) -> some View {
        if on {
            content.onDrag { TileDrop.dragging = id
                let p = NSItemProvider(); let d = Data(id.utf8); p.registerDataRepresentation(forTypeIdentifier: UTType.tile.identifier, visibility: .ownProcess) { $0(d, nil); return nil }; return p }
        } else { content }
    }
}
/// Another tile lands beside this one; files go to the widget.
private struct TileDrop: DropDelegate {
    @MainActor static var dragging: String?
    let item: WidgetItem, info: WidgetInfo, side: Bool, size: CGSize
    @Binding var after: Bool?; @Binding var fileOver: Bool
    private func isTile(_ i: DropInfo) -> Bool { i.hasItemsConforming(to: [.tile]) }
    private func past(_ i: DropInfo) -> Bool { side ? i.location.y > size.height / 2 : i.location.x > size.width / 2 }
    func validateDrop(info i: DropInfo) -> Bool { isTile(i) ? EditMode.shared.on : info.drop != nil && i.hasItemsConforming(to: [.fileURL]) }
    func dropEntered(info i: DropInfo) { if !isTile(i) { fileOver = info.drop != nil } }
    func dropUpdated(info i: DropInfo) -> DropProposal? {
        guard isTile(i) else { return DropProposal(operation: .copy) }
        let a = Self.dragging == nil || Self.dragging == item.id ? nil : past(i); if a != after { after = a }; return DropProposal(operation: .move)
    }
    func dropExited(info i: DropInfo) { after = nil; fileOver = false }
    func performDrop(info i: DropInfo) -> Bool {
        // Once more after the tiles have moved: macOS can send a last update to whichever tile ends up under the pointer.
        defer { after = nil; fileOver = false; DispatchQueue.main.async { after = nil } }
        if isTile(i) { guard let id = Self.dragging else { return false }; Self.dragging = nil; store.arrange(id, beside: item.id, after: past(i)); return true }
        guard let drop = info.drop else { return false }
        for p in i.itemProviders(for: [.fileURL]) { _ = p.loadObject(ofClass: URL.self) { u, _ in if let u, u.isFileURL { DispatchQueue.main.async { drop(item.id, [u]) } } } }
        return true
    }
}

/// Takes only the width its content needs, up to a limit, so long text is cut instead of stretching the tile.
struct ClampWidth: Layout {
    var max: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.first?.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)) ?? .zero
        return CGSize(width: Swift.min(max, ideal.width.rounded(.up)), height: proposal.height ?? ideal.height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews.first?.place(at: b.origin, proposal: ProposedViewSize(b.size)) }
}
