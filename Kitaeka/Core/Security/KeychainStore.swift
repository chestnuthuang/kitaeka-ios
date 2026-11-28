import Foundation
import Security

/// Generic passwords in this app's Keychain, on this device only (no iCloud sync, SPEC §8.2). Adapted from
/// yomika-ios without the shared access group, as Kitaeka has no extension.
enum KeychainStore {
    static let service = "com.alvin.kitaeka"

    static func set(_ value: String, for account: String) -> OSStatus {
        let query = baseQuery(account)
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil)
    }

    static func get(_ account: String) -> Result<String?, KeychainError> {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            return .success((result as? Data).flatMap { String(data: $0, encoding: .utf8) })
        case errSecItemNotFound:
            return .success(nil)
        default:
            return .failure(KeychainError(status: status))
        }
    }

    static func delete(_ account: String) -> OSStatus {
        let status = SecItemDelete(baseQuery(account) as CFDictionary)
        return status == errSecItemNotFound ? errSecSuccess : status
    }

    private static func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }
}

struct KeychainError: Error, CustomStringConvertible {
    let status: OSStatus

    var description: String {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "unknown"
        return "OSStatus \(status): \(message)"
    }
}

/// The user's OpenAI key. Only ever in the Keychain: never in SwiftData, UserDefaults, backups or logs.
enum APIKeyStore {
    static let defaultAccount = "apikey.openai"

    static func key(account: String = defaultAccount) -> Result<String?, KeychainError> {
        KeychainStore.get(account)
    }

    static func save(_ key: String, account: String = defaultAccount) throws(KeychainError) {
        let status = KeychainStore.set(key, for: account)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    static func clear(account: String = defaultAccount) throws(KeychainError) {
        let status = KeychainStore.delete(account)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    /// Enough to recognise the key, e.g. "sk-…a1b2".
    static func masked(_ key: String) -> String {
        guard key.count > 8 else { return String(repeating: "•", count: key.count) }
        return "\(key.prefix(3))…\(key.suffix(4))"
    }
}
