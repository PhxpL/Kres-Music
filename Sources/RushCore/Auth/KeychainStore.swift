import Foundation

/// Persists sensitive app credentials under Application Support with `0600`
/// owner-only permissions instead of the legacy login keychain.
/// Ad-hoc signed macOS builds change CDHash on every release, which otherwise
/// triggers the "wants to use your confidential information in your keychain"
/// password prompt on first launch after installing a new DMG.
public enum KeychainStore {
    static let directoryURL = AppFolder.url.appendingPathComponent("credentials", isDirectory: true)

    private static func fileURL(forAccount account: String) -> URL {
        let safeName = account.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? account
        return directoryURL.appendingPathComponent(safeName, isDirectory: false)
    }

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
        let fm = FileManager.default
        do {
            try fm.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)]
            )
            try? fm.setAttributes(
                [.posixPermissions: NSNumber(value: 0o700)],
                ofItemAtPath: directoryURL.path
            )
            let url = fileURL(forAccount: account)
            let tmp = directoryURL.appendingPathComponent(".\(account).tmp-\(UUID().uuidString)")
            guard fm.createFile(
                atPath: tmp.path,
                contents: data,
                attributes: [.posixPermissions: NSNumber(value: 0o600)]
            ) else {
                return false
            }
            if fm.fileExists(atPath: url.path) {
                _ = try fm.replaceItemAt(url, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: url)
            }
            return true
        } catch {
            return false
        }
    }

    public static func loadData(forAccount account: String) -> Data? {
        let url = fileURL(forAccount: account)
        return try? Data(contentsOf: url)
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
        try? FileManager.default.removeItem(at: fileURL(forAccount: account))
    }
}
