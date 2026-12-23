import Foundation

/// Persists sensitive app credentials under Application Support with `0600`
/// owner-only permissions instead of the legacy login keychain.
/// Ad-hoc signed macOS builds change CDHash on every release, which otherwise
/// triggers the "wants to use your confidential information in your keychain"
/// password prompt on first launch after installing a new DMG.
public enum KeychainStore {
    static let directoryURL: URL = {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        // Only the app itself opens the real sign-in. A test run signs out, which must not reach it.
        let isApp = Bundle.main.bundleIdentifier == "com.kresmusic.player"
        return appSupport
            .appendingPathComponent(isApp ? "KresMusic" : "KresMusic Tests", isDirectory: true)
            .appendingPathComponent("credentials", isDirectory: true)
    }()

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
            let url = fileURL(forAccount: account)
            try data.write(to: url, options: .atomic)
            try fm.setAttributes(
                [.posixPermissions: NSNumber(value: 0o600)],
                ofItemAtPath: url.path
            )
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
