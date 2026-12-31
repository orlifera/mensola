import Foundation

/// One Claude Code session, as Grafite's hooks keep it: a small file for each. Only what the pill shows is read.
struct ClaudeSession: Equatable, Identifiable {
    /// In the order they matter: a session that asks comes first.
    enum State: Int, CaseIterable { case asking, working, idle }
    var id: String, state: State, folder: String, app: String?, pid: Int32, first: String?, since: Date?

    /// Nil for a file that is not a session, or that says something this version does not know.
    static func parse(_ d: Data) -> ClaudeSession? {
        let states: [String: State] = ["permesso": .asking, "domanda": .asking, "lavora": .working, "aspetta": .idle, "pronta": .idle]
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let id = o["id"] as? String, !id.isEmpty,
              let state = (o["stato"] as? String).flatMap({ states[$0] }), let pid = (o["pid"] as? Int).flatMap(Int32.init(exactly:)), pid > 1 else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // A working session counts from the start of its turn, the others from when they stopped.
        let since = ((state == .working ? o["inizioTurno"] : nil) ?? o["ultimoEvento"]).flatMap { $0 as? String }.flatMap(f.date)
        return ClaudeSession(id: id, state: state, folder: o["cartella"] as? String ?? "", app: o["app"] as? String, pid: pid, first: (o["primaIstruzione"] as? String).flatMap { $0.isEmpty ? nil : $0 }, since: since)
    }
    /// The project: the last part of the folder.
    var name: String { let n = (folder as NSString).lastPathComponent; return n.isEmpty || n == "/" ? "Session" : n }
}

enum Claude {
    /// Who asks first, then who works, then the rest. Within a group, the one that has waited longest.
    static func sorted(_ s: [ClaudeSession]) -> [ClaudeSession] {
        s.sorted { a, b in (a.state.rawValue, a.since ?? .distantFuture, a.id) < (b.state.rawValue, b.since ?? .distantFuture, b.id) }
    }
    static func count(_ s: [ClaudeSession], _ state: ClaudeSession.State) -> Int { s.filter { $0.state == state }.count }
    static func says(_ state: ClaudeSession.State) -> String { switch state { case .asking: "asks you"; case .working: "working"; case .idle: "waiting for you" } }
    /// "2 min", "3 h", "5 d". Empty without a time.
    static func ago(_ since: Date?, now: Date) -> String {
        guard let since else { return "" }
        let m = max(0, Int(now.timeIntervalSince(since) / 60))
        return m < 1 ? "now" : m < 60 ? "\(m) min" : m < 1440 ? "\(m / 60) h" : "\(m / 1440) d"
    }
    /// For VoiceOver: "Claude Code: 1 asks you, 2 working".
    static func summary(_ s: [ClaudeSession]) -> String {
        "Claude Code: " + ClaudeSession.State.allCases.compactMap { st in let n = count(s, st); return n > 0 ? "\(n) \(says(st))" : nil }.joined(separator: ", ")
    }
}
