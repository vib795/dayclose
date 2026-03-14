import Foundation
import CryptoKit

/// NSValueTransformer that AES-GCM encrypts String values stored in Core Data Transformable attributes.
/// Register once before loading the persistent store: `EncryptedStringTransformer.register()`
final class EncryptedStringTransformer: ValueTransformer {

    static let name = NSValueTransformerName("EncryptedStringTransformer")
    private static var key: SymmetricKey = KeychainManager.getOrCreateEncryptionKey()

    static func register() {
        let transformer = EncryptedStringTransformer()
        ValueTransformer.setValueTransformer(transformer, forName: name)
    }

    // MARK: - ValueTransformer

    override class func transformedValueClass() -> AnyClass {
        return NSData.self
    }

    override class func allowsReverseTransformation() -> Bool {
        return true
    }

    /// String → encrypted Data
    override func transformedValue(_ value: Any?) -> Any? {
        guard let string = value as? String,
              let data = string.data(using: .utf8) else { return nil }
        do {
            let sealed = try AES.GCM.seal(data, using: Self.key)
            return sealed.combined as NSData?
        } catch {
            return nil
        }
    }

    /// Encrypted Data → String
    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        do {
            let box = try AES.GCM.SealedBox(combined: data)
            let decrypted = try AES.GCM.open(box, using: Self.key)
            return String(data: decrypted, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
