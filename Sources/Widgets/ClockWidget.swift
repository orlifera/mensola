import SwiftUI

@MainActor enum ClockWidget {
    static let info = WidgetInfo(type: "clock", name: "Clock", about: "Time and date, plus other time zones", tone: 0, symbol: "clock", tick: { _ in 60 },
        face: { _, now in AnyView(Group { Big(Fmt.time(now)); Sub(Fmt.date(now, "EEE d MMM")) }) }, card: { AnyView(ClockCard(item: $0, now: $1)) })
}
private struct ClockCard: View {
    let item: WidgetItem, now: Date
    @State private var search = ""
    var body: some View {
        let zones = item.cfg["zones"].array?.compactMap(\.string) ?? []
        Card {
            if zones.isEmpty { Hint("Add a city to see its time next to yours.") }
            ForEach(zones, id: \.self) { z in
                let tz = TimeZone(identifier: z) ?? .current
                HStack { Row(Self.city(z), Fmt.time(now, tz), note: Fmt.date(now, "EEEE", tz)); IconButton("xmark", "Remove \(Self.city(z))") { save(zones.filter { $0 != z }) } }
            }
            TextField("Add a time zone", text: $search, prompt: Text("Add a city, such as Tokyo")).textFieldStyle(.roundedBorder)
            if !search.isEmpty {
                let q = search.replacingOccurrences(of: " ", with: "_"), hits = TimeZone.knownTimeZoneIdentifiers.filter { $0.localizedCaseInsensitiveContains(q) && !zones.contains($0) }.prefix(6)
                if hits.isEmpty { Hint("No time zone by that name.") }
                ForEach(hits, id: \.self) { z in Button { save(zones + [z]); search = "" } label: { Label(z.replacingOccurrences(of: "_", with: " "), systemImage: "plus") }.buttonStyle(.plain) }
            }
        }
    }
    private func save(_ z: [String]) { store.set(item.id, ["zones": .array(z.map(JSON.string))]) }
    static func city(_ z: String) -> String { (z.split(separator: "/").last.map(String.init) ?? z).replacingOccurrences(of: "_", with: " ") }
}
