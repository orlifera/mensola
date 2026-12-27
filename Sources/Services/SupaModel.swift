import Foundation
import Security

/// One secret in the login keychain.
/// An ad-hoc signed app is a new app to the keychain after every update. A newer build may overwrite the item an older one made,
/// but not delete it, and macOS asks before it may read it ("Always Allow" settles that until the next update).
struct Keychain: SecretStore {
    var account: String, label: String
    var service = "app.mensola.shelf" + (customData == nil ? "" : ".dev")
    private var item: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] }
    func read() throws -> String? {
        var q = item, out: CFTypeRef?; q[kSecReturnData as String] = true
        let s = SecItemCopyMatching(q as CFDictionary, &out)
        if s == errSecItemNotFound { return nil }
        guard s == errSecSuccess, let d = out as? Data else { throw Problem("Keychain answered \(s)") }
        return String(decoding: d, as: UTF8.self).nilIfEmpty
    }
    func save(_ value: String) throws {
        // A fresh item belongs to this build, so replace it when that is allowed.
        SecItemDelete(item as CFDictionary)
        let data = [kSecValueData as String: Data(value.utf8)]
        var s = SecItemAdd(item.merging(data) { $1 }.merging([kSecAttrLabel as String: label]) { $1 } as CFDictionary, nil)
        if s == errSecDuplicateItem { s = SecItemUpdate(item as CFDictionary, data as CFDictionary) }
        guard s == errSecSuccess else { throw Problem("Keychain answered \(s)") }
    }
    func clear() {
        let s = SecItemDelete(item as CFDictionary)
        if s != errSecSuccess && s != errSecItemNotFound { SecItemUpdate(item as CFDictionary, [kSecValueData as String: Data()] as CFDictionary) }
    }
}

@MainActor @Observable final class SupaModel {
    static let shared = SupaModel()
    private(set) var status = SupabaseClient.Status()
    @ObservationIgnored let client = SupabaseClient(folder: dataFolder, secrets: Keychain(account: "supabase-refresh-token", label: "Mensola Supabase session"), session: {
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
