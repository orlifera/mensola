import SwiftUI

/// One widget: a face for the tile and a card that opens from it.
struct WidgetInfo {
    var type: String, name: String, about: String, tone: Int, symbol: String
    var noCard = false, noSize = false, hasControls = false
    /// Drawn straight on the bar, without a tile behind it.
    var bare: (WidgetItem) -> Bool = { _ in false }
    /// Seconds between redraws, for faces that show the time.
    var tick: (WidgetItem) -> TimeInterval? = { _ in nil }
    var fill: (Date) -> Double? = { _ in nil }
    var drop: ((String, [URL]) -> Void)?
    /// Opens this widget's editor in the settings, for widgets that are not edited in a card.
    var edit: ((String) -> Void)?
    var face: (WidgetItem, Date) -> AnyView = { _, _ in AnyView(EmptyView()) }
    var card: (WidgetItem, Date) -> AnyView = { _, _ in AnyView(EmptyView()) }
}

@MainActor enum Widgets {
    static let builtIn: [WidgetInfo] = [ClockWidget.info, WeatherWidget.info, LauncherWidget.info, MostUsedWidget.info, TodoWidget.info, NoteWidget.info, FocusWidget.info, WaterWidget.info, MediaWidget.info, FilesWidget.info, SystemWidget.info, ControlsWidget.info, ClipboardWidget.info, CalculatorWidget.info, CalendarWidget.info, GitHubWidget.info, NumberWidget.info, InboxWidget.info, ChecksWidget.info, WaitingWidget.info, SupabaseWidget.info, dividerInfo, CountdownWidget.info, ColorWidget.info]
    private static let byType = Dictionary(uniqueKeysWithValues: builtIn.map { ($0.type, $0) })
    /// The built-in widgets and any a code has added.
    static var all: [WidgetInfo] { builtIn + PrivateWidgets.shared.list.map(PrivateTile.info) }
    static func info(_ type: String) -> WidgetInfo? { byType[type] ?? PrivateWidgets.shared.list.first { $0.type == type }.map(PrivateTile.info) }
    private static let dividerInfo = WidgetInfo(type: "divider", name: "Divider", about: "A thin line to separate groups of tiles", tone: 5, symbol: "line.diagonal", noCard: true, noSize: true)
}

// MARK: Pieces of a tile

struct Big: View {
    let text: String; init(_ t: String) { text = t }
    @Environment(\.look) private var look
    var body: some View { Text(text).font(.system(size: 25 * look.scale, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6) }
}
/// Small text under the value. Compact tiles leave it out, but VoiceOver still reads it.
struct Sub: View {
    let text: String; init(_ t: String) { text = t }
    @Environment(\.look) private var look
    var body: some View {
        if look.compact { Color.clear.frame(width: 0, height: 0).accessibilityElement().accessibilityLabel(text) }
        else { Text(text).font(.system(size: 11.5 * look.scale)).opacity(0.82).truncationMode(.tail) }
    }
}
struct TileIcon: View {
    let name: String; init(_ n: String) { name = n }
    @Environment(\.look) private var look
    var body: some View { Image(systemName: name).font(.system(size: 17 * look.scale, weight: .medium)).foregroundStyle(look.tone.accent).accessibilityHidden(true) }
}

// MARK: Pieces of a card

struct IconButton: View {
    let symbol: String, label: String, action: () -> Void
    init(_ s: String, _ l: String, action: @escaping () -> Void) { symbol = s; label = l; self.action = action }
    var body: some View { Button(action: action) { Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(.primary.opacity(0.75)).accessibilityLabel(label).help(label) }
}
struct Hint: View { let text: String; init(_ t: String) { text = t }; var body: some View { Text(text).font(.system(size: 12)).foregroundStyle(.primary.opacity(0.75)).fixedSize(horizontal: false, vertical: true) } }
struct Row: View {
    let label: String, value: String, note: String?
    init(_ l: String, _ v: String, note: String? = nil) { label = l; value = v; self.note = note }
    var body: some View {
        HStack { VStack(alignment: .leading, spacing: 1) { Text(label).lineLimit(1); if let note, !note.isEmpty { Text(note).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.75)) } }; Spacer(); Text(value).fontWeight(.semibold).monospacedDigit() }
            .padding(.vertical, 3).accessibilityElement(children: .combine)
    }
}
struct HugeText: View { let text: String; init(_ t: String) { text = t }; var body: some View { Text(text).font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4) } }
/// A labelled text field with one button.
struct OneField: View {
    let label: String, prompt: String, button: String, clears: Bool, action: (String) -> Void
    @State private var text: String
    init(_ label: String, prompt: String, value: String = "", button: String = "Save", clears: Bool = false, action: @escaping (String) -> Void) { self.label = label; self.prompt = prompt; self.button = button; self.clears = clears; self.action = action; _text = State(initialValue: value) }
    private func go() { action(text.trimmingCharacters(in: .whitespacesAndNewlines)); if clears { text = "" } }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) { Text(label); HStack { TextField(label, text: $text, prompt: Text(prompt)).textFieldStyle(.roundedBorder).labelsHidden().onSubmit(go); Button(button, action: go) } }
    }
}
struct Card<C: View>: View { @ViewBuilder let content: C; var body: some View { VStack(alignment: .leading, spacing: 10) { content }.frame(maxWidth: .infinity, alignment: .leading) } }

// MARK: Data from the network

/// A remembered answer for one widget, shared by its tile on every display and its card.
@MainActor @Observable final class Feed<T> {
    private(set) var value: T?
    private(set) var error: String?
    private(set) var busy = false
    @ObservationIgnored private var key = ""
    @ObservationIgnored private var at = Date.distantPast
    #if DEBUG
    /// An invented answer, which counts as fresh.
    func show(_ v: T, for key: String) { self.key = key; value = v; at = .now }
    #endif
    func refresh(_ key: String, every: TimeInterval, _ work: () async throws -> T) async {
        if key != self.key { self.key = key; value = nil; error = nil; at = .distantPast; busy = false }
        guard !key.isEmpty, !busy, Date.now.timeIntervalSince(at) > (error == nil ? every : 60) else { return }
        busy = true
        do { let v = try await work(); if key == self.key { value = v; error = nil } }
        catch { if key == self.key, !(error is CancellationError), (error as? URLError)?.code != .cancelled { self.error = Problem.say(error) } }
        if key == self.key { busy = false; at = .now }
    }
}
@MainActor enum Feeds {
    private static var all: [String: AnyObject] = [:]
    static func of<T>(_ w: WidgetItem, _: T.Type) -> Feed<T> { if let f = all[w.id] as? Feed<T> { return f }; let f = Feed<T>(); all[w.id] = f; return f }
}
extension View {
    /// Keeps a feed fresh for as long as the tile is on the bar.
    func loads<T>(_ feed: Feed<T>, _ key: String, every: TimeInterval, _ work: @escaping () async throws -> T) -> some View {
        task(id: key) { while !Task.isCancelled { if !Shelf.shared.hiddenByUser { await feed.refresh(key, every: every, work) }; try? await Task.sleep(for: .seconds(20), tolerance: .seconds(10)) } }
    }
}
