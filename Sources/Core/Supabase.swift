import Foundation

/// Where the refresh token lives. The app uses the Keychain; tests use memory.
protocol SecretStore: Sendable {
    func read() throws -> String?
    func save(_ value: String) throws
    func clear()
}

struct Count: Sendable, Equatable { var n: Int?, error: String? }
struct CountQuery: Sendable, Equatable { var table: String, filters: [Filter] = []; struct Filter: Sendable, Equatable { var column: String, test: String } }

/// Signs in as the person, so row level security decides what they see. The password is never stored.
actor SupabaseClient {
    struct Config: Codable, Equatable, Sendable { var url: String, key: String, email: String }
    struct Status: Equatable, Sendable { var url = "", key = "", email = "", signedIn = false, kept = true }
    private struct Session: Decodable { var access_token: String, refresh_token: String, expires_in: Double? }
    private struct HTTPProblem: Error { var status: Int, text: String }

    private let file: URL, secrets: SecretStore, http: URLSession
    private var cfg: Config?, refresh: String?, access: String?, expires = Date.distantPast, kept = true
    private var refreshing: Task<Void, Error>?, cache: [String: (at: Date, n: Int)] = [:], loaded = false

    init(folder: URL, secrets: SecretStore, session: URLSession) { file = folder.appendingPathComponent("supabase.json"); self.secrets = secrets; http = session }

    private func load() {
        guard !loaded else { return }; loaded = true
        cfg = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Config.self, from: $0) }
        if cfg != nil { refresh = try? secrets.read() }
    }
    func status() -> Status { load(); return Status(url: cfg?.url ?? "", key: cfg?.key ?? "", email: cfg?.email ?? "", signedIn: refresh != nil, kept: kept) }

    static func origin(_ text: String) throws -> String {
        guard let u = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), let host = u.host, !host.isEmpty else { throw Problem("That project address does not look right") }
        guard u.scheme?.lowercased() == "https" else { throw Problem("The project address must start with https://") }
        return "https://" + host + (u.port.map { ":\($0)" } ?? "")
    }

    private func post(_ path: String, _ body: [String: String], cfg: Config, bearer: String? = nil) async throws -> Data {
        var q = URLRequest(url: URL(string: cfg.url + path)!, timeoutInterval: 12); q.httpMethod = "POST"
        q.setValue(cfg.key, forHTTPHeaderField: "apikey"); q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let bearer { q.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        q.httpBody = try JSONEncoder().encode(body)
        let (d, r) = try await http.data(for: q), code = (r as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let j = try? JSONDecoder().decode(JSON.self, from: d)
            let text = j?["error_code"].string == "invalid_credentials" ? "Wrong email or password" : j?["msg"].string ?? j?["error_description"].string ?? j?["message"].string ?? "Supabase answered \(code)"
            throw HTTPProblem(status: code, text: text)
        }
        return d
    }
    private func take(_ d: Data) throws {
        guard let s = try? JSONDecoder().decode(Session.self, from: d) else { throw Problem("Supabase did not return a session") }
        access = s.access_token; refresh = s.refresh_token; expires = Date.now.addingTimeInterval(s.expires_in ?? 3600)
        do { try secrets.save(s.refresh_token); kept = true } catch { kept = false }
    }

    func signIn(url: String, key: String, email: String, password: String) async throws -> Status {
        load()
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines), email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: \.isWhitespace) else { throw Problem("Paste the publishable key") }
        guard !email.isEmpty, !password.isEmpty else { throw Problem("Enter your email and password") }
        let c = Config(url: try Self.origin(url), key: key, email: email)
        do { let d = try await post("/auth/v1/token?grant_type=password", ["email": email, "password": password], cfg: c); cfg = c; cache = [:]; try take(d) }
        catch let e as HTTPProblem { throw Problem(e.text) }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(c).write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return status()
    }
    func signOut() async -> Status {
        load(); let t = access; forget()
        if let t, let cfg { _ = try? await post("/auth/v1/logout?scope=local", [:], cfg: cfg, bearer: t) }
        return status()
    }
    private func forget() { access = nil; refresh = nil; expires = .distantPast; cache = [:]; secrets.clear() }

    private func token() async throws -> String {
        load()
        guard cfg != nil, refresh != nil else { throw Problem("Sign in to Supabase in Settings") }
        if let access, Date.now < expires.addingTimeInterval(-60) { return access }
        // Refresh tokens work once, so everyone waiting shares a single refresh.
        let job = refreshing ?? Task { try await self.renew() }
        refreshing = job; defer { if refreshing == job { refreshing = nil } }
        try await job.value
        guard let access else { throw Problem("Sign in to Supabase in Settings") }; return access
    }
    private func renew() async throws {
        guard let cfg, let old = refresh else { throw Problem("Sign in to Supabase in Settings") }
        do {
            let d = try await post("/auth/v1/token?grant_type=refresh_token", ["refresh_token": old], cfg: cfg)
            guard refresh == old else { return } // signed out or in again meanwhile
            try take(d)
        } catch let e as HTTPProblem {
            if [400, 401, 403].contains(e.status) { if refresh == old { forget() }; throw Problem("Signed out. Sign in again in Settings") }
            throw Problem(e.text)
        }
    }

    func count(_ q: CountQuery) async throws -> Int { try await count(q, retry: true) }
    private func count(_ q: CountQuery, retry: Bool) async throws -> Int {
        guard q.table.range(of: #"^[\w-]{1,63}$"#, options: .regularExpression) != nil else { throw Problem("That table name does not look right") }
        guard q.filters.allSatisfy({ $0.column.range(of: #"^\w{1,63}$"#, options: .regularExpression) != nil }) else { throw Problem("Check the column names for \(q.table)") }
        let token = try await token(); guard let cfg else { throw Problem("Sign in to Supabase in Settings") }
        let address = "\(cfg.url)/rest/v1/\(q.table.escaped)?select=*" + q.filters.map { "&\($0.column)=\($0.test.escaped)" }.joined()
        if let hit = cache[address], Date.now.timeIntervalSince(hit.at) < 60 { return hit.n }
        var r = URLRequest(url: URL(string: address)!, timeoutInterval: 15); r.httpMethod = "HEAD"
        for (k, v) in ["apikey": cfg.key, "Authorization": "Bearer " + token, "Prefer": "count=exact"] { r.setValue(v, forHTTPHeaderField: k) }
        let (_, resp) = try await http.data(for: r); let h = resp as? HTTPURLResponse, code = h?.statusCode ?? 0
        if code == 401 && retry { if access == token { expires = .distantPast }; return try await count(q, retry: false) }
        if code == 404 { throw Problem("No table called \(q.table)") }
        guard (200..<300).contains(code) else { throw Problem(code == 400 ? "Check the column names for \(q.table)" : code == 401 || code == 403 ? "No access to \(q.table)" : "Supabase answered \(code)") }
        guard let n = h?.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap({ Int($0) }) else { throw Problem("Supabase did not return a count") }
        cache = cache.filter { Date.now.timeIntervalSince($0.value.at) < 60 }; cache[address] = (.now, n); return n
    }
    /// One answer per question, so one bad table does not blank the rest.
    func counts(_ list: [CountQuery]) async -> [Count] {
        await withTaskGroup(of: (Int, Count).self) { g in
            for (i, q) in list.enumerated() { g.addTask { do { return (i, Count(n: try await self.count(q), error: nil)) } catch { return (i, Count(n: nil, error: Problem.say(error))) } } }
            var out = [Count](repeating: Count(), count: list.count); for await (i, c) in g { out[i] = c }; return out
        }
    }
}

/// What the Parkito widget asks. Status is matched without regard to case.
enum Parkito {
    struct Row { var label: String, query: CountQuery }
    struct Group { var title: String, rows: [Row] }
    static func iso(_ d: Date) -> String { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.string(from: d) }
    static func groups(_ now: Date = .now, calendar: Calendar = .current) -> [Group] {
        let midnight = "gte." + iso(calendar.startOfDay(for: now)); func ago(_ d: Double) -> String { "gte." + iso(now.addingTimeInterval(-d * 86400)) }
        func q(_ label: String, _ table: String, _ f: (String, String)...) -> Row { Row(label: label, query: CountQuery(table: table, filters: f.map { .init(column: $0.0, test: $0.1) })) }
        let t = "pkt_support_tickets", r = "pkt_reservations", ok = ("status", "ilike.confirmed"), open = ("status", "eq.open")
        return [
            Group(title: "Tickets", rows: [
                q("Open", t, open), q("Open, critical or high", t, open, ("priority", "in.(critical,high)")), q("Open, technical or device", t, open, ("category", "in.(technical,device)")),
                q("New today", t, ("created_at", midnight)), q("New, last 7 days", t, ("created_at", ago(7))), q("Technical, last 7 days", t, ("category", "eq.technical"), ("created_at", ago(7)))]),
            Group(title: "Reservations", rows: [
                q("Created today", r, ("created_at", midnight)), q("Active right now", r, ok, ("start_datetime", "lte." + iso(now)), ("end_datetime", "gte." + iso(now))),
                q("Starting in the next 24 hours", r, ok, ("start_datetime", "gte." + iso(now)), ("start_datetime", "lte." + iso(now.addingTimeInterval(86400)))),
                q("Created, last 7 days", r, ("created_at", ago(7))), q("Refunds, last 7 days", "pkt_refunds", ("created_at", ago(7))),
                q("Refunds with an error, last 30 days", "pkt_refunds", ("processing_error", "not.is.null"), ("created_at", ago(30))), q("Service bookings today", "srv_reservations", ("created_at", midnight))])]
    }
}
