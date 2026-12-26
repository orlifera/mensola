import Foundation
import Security

/// The refresh token in the login keychain.
struct Keychain: SecretStore {
    private var item: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.mensola.shelf" + (customData == nil ? "" : ".dev"), kSecAttrAccount as String: "supabase-refresh-token"] }
    func read() throws -> String? {
        var q = item, out: CFTypeRef?; q[kSecReturnData as String] = true
        let s = SecItemCopyMatching(q as CFDictionary, &out)
        if s == errSecItemNotFound { return nil }
        guard s == errSecSuccess, let d = out as? Data else { throw Problem("Keychain answered \(s)") }; return String(decoding: d, as: UTF8.self)
    }
    func save(_ value: String) throws {
        let data = [kSecValueData as String: Data(value.utf8)]
        var s = SecItemUpdate(item as CFDictionary, data as CFDictionary)
        if s == errSecItemNotFound { s = SecItemAdd(item.merging(data) { $1 }.merging([kSecAttrLabel as String: "Mensola Supabase session"]) { $1 } as CFDictionary, nil) }
        guard s == errSecSuccess else { throw Problem("Keychain answered \(s)") }
    }
    func clear() { SecItemDelete(item as CFDictionary) }
}

@MainActor @Observable final class SupaModel {
    static let shared = SupaModel()
    private(set) var status = SupabaseClient.Status()
    @ObservationIgnored let client = SupabaseClient(folder: dataFolder, secrets: Keychain(), session: {
        let c = URLSessionConfiguration.ephemeral; c.httpAdditionalHeaders = ["User-Agent": "Mensola"]; return URLSession(configuration: c)
    }())
    @ObservationIgnored private var timer: Timer?
    func start() {
        refresh()
        // Picks up a session that ended on the server.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in MainActor.assumeIsolated { SupaModel.shared.refresh() } }; timer?.tolerance = 20
    }
    func refresh() { Task { let s = await client.status(); if s != status { status = s } } }
    func signIn(url: String, key: String, email: String, password: String) async throws { status = try await client.signIn(url: url, key: key, email: email, password: password) }
    func signOut() async { status = await client.signOut() }
}
