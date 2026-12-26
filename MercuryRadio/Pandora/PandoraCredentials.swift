import Foundation
import Security

/// Opt-in storage; passwords and session tokens never go into UserDefaults.
@MainActor
enum PandoraCredentials {
    // Mercury Radio identity; legacy login storage is intentionally not migrated.
    private static let service = "app.mercuryradio.MercuryRadio.Pandora"
    struct Login: Codable { let email: String; let password: String }
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: "login"]
    }
    static func read() -> Login? { try? readForStartup() }
    /// Preserve temporary Keychain failures so locked startup can retry on unlock.
    static func readForStartup() throws -> Login? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw failure(status) }
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode(Login.self, from: data)
    }
    static func save(email: String, password: String) throws {
        let data = try JSONEncoder().encode(Login(email: email, password: password))
        var values: [String: Any] = [kSecValueData as String: data]
        // CarPlay can launch while locked. Remains device-local and requires one
        // unlock after reboot; updating also migrates previously saved logins.
        #if os(iOS)
        values[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item.merge(values) { _, new in new }
            #if !os(iOS)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            #endif
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw failure(status) }
    }
    static func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw failure(status) }
    }
    private static func failure(_ status: OSStatus) -> NSError {
        NSError(domain: "MercuryRadio.Keychain", code: Int(status), userInfo: [NSLocalizedDescriptionKey: "Could not update the saved Pandora login in Keychain (\(status))."])
    }
}
