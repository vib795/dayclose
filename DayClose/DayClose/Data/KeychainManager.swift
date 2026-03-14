import Foundation
import Security
import CryptoKit

enum KeychainManager {
    private static let tag = "com.dayclose.encryption.v1"

    static func getOrCreateEncryptionKey() -> SymmetricKey {
        if let existing = loadKey() {
            return existing
        }
        let key = SymmetricKey(size: .bits256)
        saveKey(key)
        return key
    }

    // MARK: - Private

    private static func loadKey() -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecAttrService as String: tag,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return SymmetricKey(data: data)
    }

    private static func saveKey(_ key: SymmetricKey) {
        var keyData = Data()
        key.withUnsafeBytes { keyData = Data($0) }

        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecAttrService as String: tag,
            kSecValueData as String: keyData,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let update: [String: Any] = [kSecValueData as String: keyData]
            SecItemUpdate(attributes as CFDictionary, update as CFDictionary)
        }
    }
}
