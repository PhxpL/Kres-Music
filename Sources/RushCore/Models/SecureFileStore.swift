import CryptoKit
import Foundation

/// Shared atomic, owner-only (`0700`/`0600`) file storage helper for credentials,
/// caches, and local user state. Keeps permissions and backup exclusion consistent
/// across `RushCore`.
public enum SecureFileStore {
    /// Creates `directoryURL` (and parents) and re-asserts `permissions` (default `0700`).
    public static func ensureDirectory(
        _ directoryURL: URL,
        permissions: Int = 0o700,
        excludeFromBackup: Bool = false,
        fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: permissions)]
        )
        try? fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: permissions)],
            ofItemAtPath: directoryURL.path
        )
        if excludeFromBackup {
            self.excludeFromBackup(directoryURL)
        }
    }

    /// Atomically writes `data` to `url` with `0700` parent directory, `0600` file
    /// permissions (re-asserted after `replaceItemAt`), and `isExcludedFromBackup = true`.
    public static func writeAtomic(
        _ data: Data,
        to url: URL,
        directoryPermissions: Int = 0o700,
        filePermissions: Int = 0o600,
        excludeFromBackup: Bool = true,
        fileManager: FileManager = .default
    ) throws {
        let directory = url.deletingLastPathComponent()
        try ensureDirectory(
            directory,
            permissions: directoryPermissions,
            excludeFromBackup: false,
            fileManager: fileManager
        )

        let temporaryURL = directory.appendingPathComponent(".\(url.lastPathComponent).tmp-\(UUID().uuidString)")
        guard fileManager.createFile(
            atPath: temporaryURL.path,
            contents: data,
            attributes: [.posixPermissions: NSNumber(value: filePermissions)]
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }

        do {
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporaryURL)
            } else {
                try fileManager.moveItem(at: temporaryURL, to: url)
            }
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw error
        }

        try? fileManager.setAttributes(
            [.posixPermissions: NSNumber(value: filePermissions)],
            ofItemAtPath: url.path
        )
        if excludeFromBackup {
            self.excludeFromBackup(url)
        }
    }

    /// Marks a file or directory as excluded from Time Machine / cloud backups.
    public static func excludeFromBackup(_ url: URL) {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutableURL.setResourceValues(values)
    }
}

public extension Data {
    /// Lowercase hexadecimal SHA-256 digest without `String(format:)` overhead.
    var sha256Hex: String {
        let digest = SHA256.hash(data: self)
        let hexDigits: StaticString = "0123456789abcdef"
        return hexDigits.withUTF8Buffer { digits in
            var output = [UInt8]()
            output.reserveCapacity(64)
            for byte in digest {
                output.append(digits[Int(byte >> 4)])
                output.append(digits[Int(byte & 0x0F)])
            }
            return String(decoding: output, as: UTF8.self)
        }
    }
}

public extension String {
    /// Lowercase hexadecimal SHA-256 digest of the UTF-8 representation.
    var sha256Hex: String {
        Data(utf8).sha256Hex
    }
}
