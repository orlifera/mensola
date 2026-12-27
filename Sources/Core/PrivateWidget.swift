import Foundation

/// A widget that is not in the public list. A code line holds its whole definition: names, tables and filters.
/// It counts rows in the person's own Supabase project with their own login, and can do nothing else.
struct PrivateWidget: Codable, Equatable {
    struct Row: Codable, Equatable { var label: String, table: String, filters: [[String]]? }
    struct Group: Codable, Equatable { var title: String, rows: [Row] }
    /// What the tile can show. `row` and `alertRow` count through all groups from 0.
    struct Headline: Codable, Equatable { var key: String, label: String, row: Int, caption: String, symbol: String?, alertRow: Int?, alertCaption: String? }
    var type: String, name: String, about: String?, symbol: String?, tone: Int?, groups: [Group], headlines: [Headline]

    static let prefix = "mensola1."
    var rows: [Row] { groups.flatMap(\.rows) }

    /// Reads a code line. The code comes from outside, so everything is checked and bounded.
    static func read(_ code: String) throws -> PrivateWidget {
        let bad = Problem("That widget code is not valid"), text = code.filter { !$0.isWhitespace }
        guard text.hasPrefix(prefix), text.count <= 6000 else { throw bad }
        var b64 = text.dropFirst(prefix.count).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let packed = Data(base64Encoded: b64), let raw = try? (packed as NSData).decompressed(using: .zlib) as Data, raw.count <= 32_000,
              let w = try? JSONDecoder().decode(PrivateWidget.self, from: raw), w.valid else { throw bad }
        return w
    }
    private var valid: Bool {
        func short(_ s: String?, _ n: Int) -> Bool { (s ?? "").count <= n }
        let n = rows.count
        return type.range(of: #"^[a-z0-9-]{1,24}$"#, options: .regularExpression) != nil && !name.isEmpty && short(name, 40) && short(about, 120) && short(symbol, 60) && (0...5).contains(tone ?? 0)
            && (1...6).contains(groups.count) && (1...24).contains(n) && (1...4).contains(headlines.count) && Set(headlines.map(\.key)).count == headlines.count
            && groups.allSatisfy { short($0.title, 60) } && rows.allSatisfy { short($0.label, 60) && short($0.table, 63) && ($0.filters ?? []).count <= 8 && ($0.filters ?? []).allSatisfy { $0.count == 2 && short($0[1], 200) } }
            && headlines.allSatisfy { short($0.label, 30) && short($0.caption, 40) && short($0.alertCaption, 30) && (0..<n).contains($0.row) && (0..<n).contains($0.alertRow ?? 0) }
    }

    func queries(_ now: Date = .now, calendar: Calendar = .current) -> [CountQuery] {
        rows.map { r in CountQuery(table: r.table, filters: (r.filters ?? []).map { .init(column: $0[0], test: Self.fill($0[1], now, calendar)) }) }
    }
    /// Replaces `{now}`, `{midnight}` and offsets such as `{now-7d}` or `{now+24h}` with a time.
    static func fill(_ test: String, _ now: Date, _ calendar: Calendar = .current) -> String {
        var out = test
        while let r = out.range(of: #"\{(now|midnight)([+-]\d{1,4}[dh])?\}"#, options: .regularExpression) {
            let t = out[r].dropFirst().dropLast(), today = t.hasPrefix("midnight"), shift = t.dropFirst(today ? 8 : 3)
            let n = Double(shift.dropLast()) ?? 0
            out.replaceSubrange(r, with: iso((today ? calendar.startOfDay(for: now) : now).addingTimeInterval(n * (shift.hasSuffix("h") ? 3600 : 86400))))
        }
        return out
    }
    static func iso(_ d: Date) -> String { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.string(from: d) }
}
