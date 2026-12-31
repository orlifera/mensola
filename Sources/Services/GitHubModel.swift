import Foundation

@MainActor @Observable final class GitHubModel {
    static let shared = GitHubModel()
    private(set) var status = GitHubClient.Status()
    @ObservationIgnored let client = GitHubClient(folder: dataFolder, secrets: Keychain(account: "github-token", label: "Mensola GitHub token"), session: {
        let c = URLSessionConfiguration.ephemeral; c.httpAdditionalHeaders = ["User-Agent": "Mensola"]; return URLSession(configuration: c)
    }())
    func refresh() {
        #if DEBUG
        if sample != nil { return }
        #endif
        Task { let s = await client.status(); if s != status { status = s } }
    }
    func signIn(_ token: String) async throws { status = try await client.signIn(token) }
    func signOut() async { status = await client.signOut() }
    #if DEBUG
    /// Sample answers for screenshots.
    private var sample: GitHubClient.Inbox?
    func showSample() {
        func pr(_ t: String, _ r: String, _ n: Int, _ c: String?) -> GitHubClient.Item { .init(title: t, repo: "acme/" + r, number: n, url: "https://github.com/acme/\(r)/pull/\(n)", checks: c) }
        sample = .init(review: .init(count: 2, items: [pr("Add dark mode to the invoice page", "billing", 482, "SUCCESS"), pr("Speed up the search index", "search", 119, "PENDING")]),
                       mine: .init(count: 3, items: [pr("Let people export their data", "web", 1204, "SUCCESS"), pr("Retry failed webhooks", "api", 877, "FAILURE"), pr("Update the onboarding copy", "web", 1198, "SUCCESS")]),
                       assigned: .init(count: 1, items: [pr("Totals are off by one cent", "billing", 475, nil)]), unread: 6)
        status = .init(login: "octocat", signedIn: true)
    }
    #endif
    func inbox() async throws -> GitHubClient.Inbox {
        #if DEBUG
        if let sample { return sample }
        #endif
        defer { refresh() }; return try await client.inbox()
    }
    func failing() async throws -> [GitHubClient.Failing] {
        #if DEBUG
        if sample != nil { return [] }
        #endif
        defer { refresh() }; return try await client.failing()
    }
    func repo(_ name: String) async throws -> Net.Repo { defer { refresh() }; return try await client.repo(name) }
}
