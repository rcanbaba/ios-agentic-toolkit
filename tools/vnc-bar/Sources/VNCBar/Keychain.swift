import Foundation
import Security

/// Generic-password items, account = the server id. Login passwords use service = the bundle id;
/// server info (Apple account, phone, notes) uses `infoService`, so the two never mix.
enum Keychain {
    static let service = Bundle.main.bundleIdentifier ?? "io.github.rcanbaba.VNCBar"
    static let infoService = service + ".info"

    struct Failure: LocalizedError {
        let status: OSStatus
        var errorDescription: String? {
            (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)"
        }
    }

    private static func query(_ id: UUID, service: String = Keychain.service) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString]
    }

    static func password(for id: UUID) -> String? {
        data(for: id).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func data(for id: UUID, service: String = Keychain.service) -> Data? {
        var q = query(id, service: service)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    /// Ids that have an item in `service`. Reads attributes only, so it never prompts.
    static func ids(service: String = Keychain.service) -> Set<UUID> {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecReturnAttributes as String: true,
                                kSecMatchLimit as String: kSecMatchLimitAll]
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return [] }
        return Set(items.compactMap { ($0[kSecAttrAccount as String] as? String).flatMap(UUID.init(uuidString:)) })
    }

    static func idsWithPassword() -> Set<UUID> { ids() }

    static func setPassword(_ password: String, for id: UUID, label: String) throws {
        try setData(Data(password.utf8), for: id, label: label)
    }

    static func setData(_ data: Data, for id: UUID, label: String, service: String = Keychain.service) throws {
        let update: [String: Any] = [kSecValueData as String: data, kSecAttrLabel as String: label]
        var status = SecItemUpdate(query(id, service: service) as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(id, service: service).merging(update) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    static func deletePassword(for id: UUID) { delete(id) }

    static func delete(_ id: UUID, service: String = Keychain.service) {
        SecItemDelete(query(id, service: service) as CFDictionary)
    }
}
