import Foundation
import Security

public enum KeychainStore {
    private static let service = "com.rush.player"

    public static func saveString(_ value: String, forAccount account: String) {
        _ = saveData(Data(value.utf8), forAccount: account)
    }

    public static func loadString(forAccount account: String) -> String? {
        guard let data = loadData(forAccount: account) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public static func saveData(_ data: Data, forAccount account: String) -> Bool {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }

        if updateStatus != errSecItemNotFound {
            SecItemDelete(baseQuery as CFDictionary)
        }

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        return addStatus == errSecSuccess
    }

    public static func loadData(forAccount account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    @discardableResult
    public static func save<T: Encodable>(_ value: T, forAccount account: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else {
            return false
        }
        return saveData(data, forAccount: account)
    }

    public static func load<T: Decodable>(_ type: T.Type, forAccount account: String) -> T? {
        guard let data = loadData(forAccount: account) else {
            return nil
        }
        return try? JSONDecoder().decode(type, from: data)
    }

    public static func delete(forAccount account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
