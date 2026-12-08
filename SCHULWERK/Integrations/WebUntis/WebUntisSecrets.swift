import Foundation
import Security

/// Abstraktion für geheime Werte. Die App verwendet den macOS-Schlüsselbund,
/// Tests eine flüchtige In-Memory-Variante.
protocol SecretStoring: Sendable {
    func secret(for key: String) -> String?
    func set(_ secret: String, for key: String) throws
    func removeSecret(for key: String)
}

struct KeychainError: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? "Code \(status)"
        return "Der Schlüsselbund konnte nicht verwendet werden: \(detail)"
    }
}

/// Speichert das WebUntis-Passwort ausschließlich im macOS-Schlüsselbund.
/// Es gelangt nie in die JSON-Datei, in Sicherungen oder in Logs.
struct KeychainSecretStore: SecretStoring, Sendable {
    var service = "de.schulwerk.webuntis"

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    func secret(for key: String) -> String? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func set(_ secret: String, for key: String) throws {
        guard let data = secret.data(using: .utf8) else {
            throw KeychainError(status: errSecParam)
        }
        removeSecret(for: key)

        var query = baseQuery(for: key)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        query[kSecAttrLabel as String] = "SCHULWERK · WebUntis"

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func removeSecret(for key: String) {
        SecItemDelete(baseQuery(for: key) as CFDictionary)
    }
}

/// Nur für Tests und Vorschauen.
final class MemorySecretStore: SecretStoring, @unchecked Sendable {
    private var storage: [String: String]
    private let lock = NSLock()

    init(_ initial: [String: String] = [:]) {
        storage = initial
    }

    func secret(for key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }

    func set(_ secret: String, for key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = secret
    }

    func removeSecret(for key: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: key)
    }
}
