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
        let fm = FileManager.default
        do {
            try fm.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)]
            )
            do {
                try fm.setAttributes(
                    [.posixPermissions: NSNumber(value: 0o700)],
                    ofItemAtPath: directoryURL.path
                )
            } catch {
                logger.warning("Failed to set credentials directory permissions: \(error.localizedDescription, privacy: .public)")
            }
            let url = fileURL(forAccount: account)
            let safeName = url.lastPathComponent
            let tmp = directoryURL.appendingPathComponent(".\(safeName).tmp-\(UUID().uuidString)")
            guard fm.createFile(
                atPath: tmp.path,
                contents: data,
                attributes: [.posixPermissions: NSNumber(value: 0o600)]
            ) else {
                logger.error("Failed to create temporary credential file")
                return false
            }
            do {
                if fm.fileExists(atPath: url.path) {
                    _ = try fm.replaceItemAt(url, withItemAt: tmp)
                } else {
                    try fm.moveItem(at: tmp, to: url)
                }
            } catch {
                try? fm.removeItem(at: tmp)
                throw error
            }
            // Re-assert owner-only permissions after atomic replacement.
            do {
                try fm.setAttributes(
                    [.posixPermissions: NSNumber(value: 0o600)],
                    ofItemAtPath: url.path
                )
            } catch {
                logger.warning("Failed to enforce 0600 permissions on credential file: \(error.localizedDescription, privacy: .public)")
            }
            var excludedURL = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            do {
                try excludedURL.setResourceValues(values)
            } catch {
                logger.warning("Failed to exclude credential file from backup: \(error.localizedDescription, privacy: .public)")
            }
            return true
        } catch {
            logger.error("Failed to save credential: \(error.localizedDescription, privacy: .public)")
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
            logger.error("Failed to delete credential: \(error.localizedDescription, privacy: .public)")
        }
    }
}
