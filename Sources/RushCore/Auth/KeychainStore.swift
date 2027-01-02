import Foundation
import os

/// Persists sensitive app credentials under Application Support with `0600`
/// owner-only permissions instead of the legacy login keychain.
/// Ad-hoc signed macOS builds change CDHash on every release, which otherwise
/// triggers the "wants to use your confidential information in your keychain"
/// password prompt on first launch after installing a new DMG.
public enum KeychainStore {
    private static let logger = Logger(subsystem: "com.kresmusic.player", category: "KeychainStore")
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
        do {
            try SecureFileStore.ensureDirectory(directoryURL, excludeFromBackup: true)
            let url = fileURL(forAccount: account)
            try SecureFileStore.writeAtomic(data, to: url)
            return true
        } catch {
            logger.error("Failed to save credential: \(error.localizedDescription, privacy: .private)")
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
        let url = fileURL(forAccount: account)
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        } catch {
            logger.error("Failed to delete credential: \(error.localizedDescription, privacy: .private)")
        }
    }
}
