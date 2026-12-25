import Foundation
import OSLog
import Security

/// A place for one secret. Tests hand in one that only lives in memory.
struct SecretStorage {
    let load: () -> Data?
    /// Returns false if it could not be stored.
    let save: (Data) -> Bool
    let delete: () -> Void

    static func keychain(_ name: String) -> SecretStorage {
        let entry: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "com.yonn2222.Zapp",
            kSecAttrAccount: name
        ]
        return SecretStorage(
            load: {
                var result: CFTypeRef?
                let query = entry.merging([kSecReturnData: true]) { $1 }
                return SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess ? result as? Data : nil
            },
            save: { data in
                SecItemDelete(entry as CFDictionary)
                let item = entry.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
                let status = SecItemAdd(item as CFDictionary, nil)
                if status != errSecSuccess {
                    Logger(subsystem: "com.yonn2222.Zapp", category: "SecretStorage").error("Keychain refused: \(status)")
                }
                return status == errSecSuccess
            },
            delete: { SecItemDelete(entry as CFDictionary) }
        )
    }
}
