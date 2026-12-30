import Foundation

struct WidgetItem: Codable, Identifiable, Equatable {
    var id = AppState.uid(), type: String, size: String?, cfg = JSON.object([:])
    init(_ type: String, _ cfg: [String: JSON] = [:]) { self.type = type; self.cfg = .object(cfg) }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        type = try c.decode(String.self, forKey: .type)
        id = c.value(.id, AppState.uid()); size = c.value(.size, nil); cfg = c.value(.cfg, .object([:]))
        if cfg.object == nil { cfg = .object([:]) }
    }
}
struct Profile: Codable, Identifiable, Equatable {
    var id = AppState.uid(), name: String, widgets: [WidgetItem]
    init(name: String, widgets: [WidgetItem]) { self.name = name; self.widgets = widgets }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = c.value(.id, AppState.uid()); name = c.value(.name, "Profile"); widgets = c.value(.widgets, Lossy<WidgetItem>()).items
    }
}
struct Todo: Codable, Identifiable, Equatable {
    var id: String, text: String, done: Bool
    init(_ text: String) { id = UUID().uuidString.lowercased(); self.text = text; done = false }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text); id = c.value(.id, UUID().uuidString.lowercased()); done = c.value(.done, false)
    }
}
struct Focus: Codable, Equatable {
    var minutes = 25, left = 1500, running = false, endsAt = 0.0, done = 0, day = Day.key()
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        minutes = max(1, c.value(.minutes, 25)); left = c.value(.left, minutes * 60); running = c.value(.running, false)
        endsAt = c.value(.endsAt, 0); done = c.value(.done, 0); day = c.value(.day, "")
    }
    /// Seconds left. Dates are kept as milliseconds since 1970, as in the first version of the app.
    func remaining(_ now: Date = .now) -> Int { running ? max(0, Int(((endsAt - now.ms) / 1000).rounded(.up))) : left }
}
struct Water: Codable, Equatable {
    var goal = 8, glasses = 0, every = 0, day = Day.key(), last = 0.0
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        goal = max(1, c.value(.goal, 8)); glasses = c.value(.glasses, 0); every = c.value(.every, 0); day = c.value(.day, ""); last = c.value(.last, 0)
    }
    func reminderDue(_ now: Date = .now, calendar: Calendar = .current) -> Bool {
        let h = calendar.component(.hour, from: now)
        return every > 0 && glasses < goal && h >= 9 && h < 21 && now.ms - last > Double(every) * 60000
    }
}
struct WidgetData: Codable, Equatable {
    var usage: [String: [String: Double]] = [:], todos: [Todo] = [], note = "", files: [String] = [], colors: [String] = [], focus = Focus(), water = Water()
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        usage = c.value(.usage, [:]); todos = c.value(.todos, Lossy<Todo>()).items; note = c.value(.note, "")
        files = c.value(.files, []); colors = c.value(.colors, []); focus = c.value(.focus, Focus()); water = c.value(.water, Water())
    }
}

enum Edge: String, Codable, CaseIterable { case bottom, top, left, right; var isSide: Bool { self == .left || self == .right } }
enum Align: String, Codable, CaseIterable { case start, center, end }

struct AppState: Codable, Equatable {
    var version = 1, theme = "system", size = 1.0, edge = Edge.bottom, align = Align.center, display = "primary"
    var autohide = false, fullscreenHide = true, active: String, profiles: [Profile], data = WidgetData()

    init() {
        let apps: [JSON] = ["/System/Library/CoreServices/Finder.app", "/System/Applications/Notes.app", "/System/Applications/Mail.app", "/Applications/Safari.app"]
            .map { .object(["kind": .string("path"), "target": .string($0), "name": .string(Day.appName($0))]) }
        let day = Profile(name: "Everyday", widgets: [.init("clock", ["zones": .array([])]), .init("weather"), .init("launcher", ["items": .array(apps)]), .init("topapps"), .init("todos"), .init("focus"), .init("media"), .init("files"), .init("system")])
        let work = Profile(name: "Work", widgets: [.init("clock", ["zones": .array([.string("America/New_York")])]), .init("calendar"), .init("launcher", ["items": .array([apps[0]])]), .init("supabase"), .init("github"), .init("clipboard"), .init("calc"), .init("controls")])
        active = day.id; profiles = [day, work]
    }
    /// Every setting has a default, so files from any earlier version load.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        profiles = try c.decode(Lossy<Profile>.self, forKey: .profiles).items
        guard !profiles.isEmpty else { throw Problem("No profiles") }
        theme = c.value(.theme, "system"); size = min(2, max(0.5, c.value(.size, 1))); edge = c.value(.edge, .bottom); align = c.value(.align, .center)
        display = c.value(.display, "primary"); autohide = c.value(.autohide, false); fullscreenHide = c.value(.fullscreenHide, true)
        data = c.value(.data, WidgetData()); active = c.value(.active, "")
        if !profiles.contains(where: { $0.id == active }) { active = profiles[0].id }
    }
    static func uid() -> String { (0..<5).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined() }

    var profileIndex: Int { profiles.firstIndex { $0.id == active } ?? 0 }
    var profile: Profile { profiles[profileIndex] }
}

/// Skips entries that cannot be read instead of failing the whole list.
struct Lossy<T: Codable & Equatable>: Codable, Equatable {
    var items: [T] = []
    init() {}
    init(from d: Decoder) throws {
        var c = try d.unkeyedContainer()
        while !c.isAtEnd { if let v = try? c.decode(T.self) { items.append(v) } else { _ = try c.decode(JSON.self) } }
    }
}
extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T { (try? decodeIfPresent(T.self, forKey: key)) ?? fallback }
}
extension Date {
    var ms: Double { timeIntervalSince1970 * 1000 }
    /// The next whole minute for 60, the next whole second for 1.
    func next(every s: TimeInterval) -> Date { Date(timeIntervalSince1970: (timeIntervalSince1970 / s).rounded(.down) * s + s) }
}

/// Day keys look like 2026-1-5, without padding.
enum Day {
    static func key(_ d: Date = .now, _ cal: Calendar = Calendar(identifier: .gregorian)) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d); return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }; guard p.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
    static func between(_ a: Date, _ b: Date) -> Int {
        let c = Calendar(identifier: .gregorian); return c.dateComponents([.day], from: c.startOfDay(for: a), to: c.startOfDay(for: b)).day ?? 0
    }
    static func appName(_ path: String) -> String { let n = (path as NSString).lastPathComponent; return n.hasSuffix(".app") ? String(n.dropLast(4)) : n }
}

enum Usage {
    static func add(_ usage: [String: [String: Double]], day: String, _ pending: [String: Double], keep: Int = 7) -> [String: [String: Double]] {
        guard let today = Day.date(day) else { return usage }
        var out = usage.filter { k, _ in Day.date(k).map { let n = Day.between($0, today); return n >= 0 && n < keep } ?? false }
        out[day, default: [:]].merge(pending, uniquingKeysWith: +); return out
    }
    static func ranked(_ usage: [String: [String: Double]]) -> [(path: String, seconds: Double)] {
        usage.values.reduce(into: [String: Double]()) { $0.merge($1, uniquingKeysWith: +) }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { ($0.key, $0.value) }
    }
}
