import CommonCrypto
import Foundation
import Security

/// Şifreleri asla düz metin saklamayız: PBKDF2-HMAC-SHA256 + rastgele tuz.
nonisolated enum PasswordHasher {
    static let iterations: UInt32 = 120_000

    nonisolated struct Record: Codable, Sendable {
        let algorithm: String
        let iterations: UInt32
        let salt: Data
        let hash: Data
    }

    nonisolated static func makeRecord(password: String) -> Record {
        let salt = randomBytes(16)
        let hash = derive(password: password, salt: salt, iterations: iterations)
        return Record(algorithm: "PBKDF2-SHA256", iterations: iterations, salt: salt, hash: hash)
    }

    nonisolated static func verify(_ password: String, against record: Record) -> Bool {
        let candidate = derive(password: password, salt: record.salt, iterations: record.iterations)
        return constantTimeEquals(candidate, record.hash)
    }

    nonisolated static func derive(password: String, salt: Data, iterations: UInt32) -> Data {
        var derived = [UInt8](repeating: 0, count: 32)
        let passwordBytes = Array(password.utf8)
        let saltBytes = [UInt8](salt)
        let status = passwordBytes.withUnsafeBufferPointer { pw in
            pw.baseAddress!.withMemoryRebound(to: CChar.self, capacity: passwordBytes.count) { pwPointer in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    pwPointer, passwordBytes.count,
                    saltBytes, saltBytes.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    iterations,
                    &derived, derived.count
                )
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 başarısız")
        return Data(derived)
    }

    nonisolated static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    /// Zamanlama saldırılarına karşı sabit süreli karşılaştırma.
    nonisolated static func constantTimeEquals(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var difference: UInt8 = 0
        for (x, y) in zip(a, b) { difference |= x ^ y }
        return difference == 0
    }
}

/// Kimlik bilgileri için Keychain sarmalayıcısı (yalnızca bu cihaz, kilit açıkken).
enum KeychainStore {
    static let service = "com.passby.credentials"

    enum KeychainError: Error { case unexpectedStatus(OSStatus) }

    static func save(_ data: Data, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    static func read(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
