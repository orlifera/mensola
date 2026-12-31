import Foundation

/// GitHub with the person's own token. The token goes to api.github.com and nowhere else, and is only ever read from.
actor GitHubClient {
    struct Status: Equatable, Sendable { var login = "", signedIn = false, kept = true }
    struct Item: Equatable, Sendable { var title: String, repo: String, number: Int, url: String, checks: String? = nil, draft = false }
    struct List: Equatable, Sendable { var count = 0, items: [Item] = [] }
    /// `unread` is nil when the token may not read notifications.
    struct Inbox: Equatable, Sendable { var review = List(), mine = List(), assigned = List(), unread: Int?; var failing: Int { mine.items.filter { $0.checks == "FAILURE" || $0.checks == "ERROR" }.count } }

    private static let api = "https://api.github.com"
    private let file: URL, secrets: SecretStore, http: URLSession
    private var token: String?, login = "", kept = true, loaded = false
    init(folder: URL, secrets: SecretStore, session: URLSession) { file = folder.appendingPathComponent("github.json"); self.secrets = secrets; http = session }

    private func load() {
        guard !loaded else { return }; loaded = true
        token = try? secrets.read()
        login = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }?["login"] ?? ""
    }
    func status() -> Status { load(); return Status(login: token == nil ? "" : login, signedIn: token != nil, kept: kept) }

    func signIn(_ text: String) async throws -> Status {
        load(); let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.range(of: #"^[A-Za-z0-9_]{20,255}$"#, options: .regularExpression) != nil else { throw Problem("Paste a GitHub token. It starts with github_pat_ or ghp_") }
        let (d, code) = try await send("/user", token: t)
        guard code != 401 else { throw Problem("GitHub does not accept that token") }
        struct User: Decodable { var login: String }
        guard code == 200, let u = try? JSONDecoder().decode(User.self, from: d) else { throw Self.problem(code) }
        token = t; login = u.login
        do { try secrets.save(t); kept = true } catch { kept = false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(["login": login]).write(to: file, options: .atomic)
        return status()
    }
    func signOut() -> Status { load(); forget(); return status() }
    private func forget() { token = nil; login = ""; secrets.clear(); try? FileManager.default.removeItem(at: file) }

    private func send(_ path: String, token: String?, body: Data? = nil) async throws -> (Data, Int) {
        var r = URLRequest(url: URL(string: Self.api + path)!, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept"); if let token { r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body { r.httpMethod = "POST"; r.httpBody = body; r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (d, resp) = try await http.data(for: r); return (d, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }
    private static func problem(_ code: Int) -> Problem { Problem(code == 404 ? "Not found" : code == 403 || code == 429 ? "Limit reached, try later" : "GitHub answered \(code)") }
    /// Ends the session when GitHub turns the token down, unless another one was added meanwhile.
    private func refused(_ used: String) -> Problem { if token == used { forget() }; return Problem("The GitHub token has expired. Add a new one in Settings") }

    static let query = """
    query {
      review: search(query: "is:open is:pr review-requested:@me archived:false", type: ISSUE, first: 5) { issueCount nodes { ...pr } }
      mine: search(query: "is:open is:pr author:@me archived:false", type: ISSUE, first: 20) { issueCount nodes { ...pr } }
      assigned: search(query: "is:open is:issue assignee:@me archived:false", type: ISSUE, first: 5) { issueCount nodes { ... on Issue { title url number repository { nameWithOwner } } } }
    }
    fragment pr on PullRequest { title url number isDraft repository { nameWithOwner } commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } }
    """
    func inbox() async throws -> Inbox {
        load(); guard let t = token else { throw Problem("Connect GitHub in Settings") }
        let (d, code) = try await send("/graphql", token: t, body: try JSONEncoder().encode(["query": Self.query]))
        guard code != 401 else { throw refused(t) }; guard code == 200 else { throw Self.problem(code) }
        let j = try JSONDecoder().decode(JSON.self, from: d)
        // A token without access to some details still gets the rest, next to a list of errors.
        guard j["data"]["mine"].object != nil else { throw Problem(j["errors"].array?.first?["message"].string ?? "GitHub did not answer the question") }
        func list(_ k: String) -> List {
            let l = j["data"][k]
            return List(count: l["issueCount"].number.flatMap { Int(exactly: $0) } ?? 0, items: (l["nodes"].array ?? []).compactMap { n in
                guard let title = n["title"].string, let url = n["url"].string, let number = n["number"].number.flatMap({ Int(exactly: $0) }) else { return nil }
                return Item(title: title, repo: n["repository"]["nameWithOwner"].string ?? "", number: number, url: url, checks: n["commits"]["nodes"].array?.first?["commit"]["statusCheckRollup"]["state"].string, draft: n["isDraft"].bool ?? false)
            })
        }
        var box = Inbox(review: list("review"), mine: list("mine"), assigned: list("assigned"), unread: nil)
        if let (n, c) = try? await send("/notifications?per_page=50", token: t), c == 200 { box.unread = (try? JSONDecoder().decode([JSON].self, from: n))?.count }
        return box
    }
    struct Failing: Equatable, Sendable { var name: String, url: String }
    static let checks = "query { viewer { repositories(first: 50, ownerAffiliations: OWNER, isFork: false, isArchived: false, orderBy: {field: PUSHED_AT, direction: DESC}) { nodes { nameWithOwner url defaultBranchRef { target { ... on Commit { statusCheckRollup { state } } } } } } } }"
    /// Your own repositories whose default branch fails its checks, among the 50 pushed to most recently.
    func failing() async throws -> [Failing] {
        load(); guard let t = token else { throw Problem("Connect GitHub in Settings") }
        let (d, code) = try await send("/graphql", token: t, body: try JSONEncoder().encode(["query": Self.checks]))
        guard code != 401 else { throw refused(t) }; guard code == 200 else { throw Self.problem(code) }
        let j = try JSONDecoder().decode(JSON.self, from: d)
        guard let nodes = j["data"]["viewer"]["repositories"]["nodes"].array else { throw Problem(j["errors"].array?.first?["message"].string ?? "GitHub did not answer the question") }
        return nodes.compactMap { n in
            // The address is opened on a click, so it has to be GitHub's.
            guard ["FAILURE", "ERROR"].contains(n["defaultBranchRef"]["target"]["statusCheckRollup"]["state"].string ?? ""), let name = n["nameWithOwner"].string, let url = n["url"].string, url.hasPrefix("https://github.com/") else { return nil }
            return Failing(name: name, url: url)
        }
    }
    /// A repository, private ones too when the token may read them. Works without a token for public ones.
    func repo(_ name: String) async throws -> Net.Repo {
        guard name.range(of: #"^[\w-]+/(?!\.{1,2}$)[\w.-]+$"#, options: .regularExpression) != nil else { throw Problem("Write it as owner/repository") }
        load(); var (d, code) = try await send("/repos/\(name)", token: token)
        if let t = token, code == 401 { _ = refused(t) }
        // Some organisations turn a token down even for what everyone may see.
        if [401, 403, 404].contains(code), token != nil || code == 401 { (d, code) = try await send("/repos/\(name)", token: nil) }
        guard code == 200 else { throw Self.problem(code) }
        return try JSONDecoder().decode(Net.Repo.self, from: d)
    }
}
