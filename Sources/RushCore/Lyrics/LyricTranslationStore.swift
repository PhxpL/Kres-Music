import CryptoKit
import Foundation

/// Translations already made, kept so that a song heard again shows its translation at once and without internet.
public actor LyricTranslationStore {
    public static let shared = LyricTranslationStore(
        folder: AppFolder.url.appendingPathComponent("LyricTranslations", isDirectory: true)
    )

    private let folder: URL
    private let limit: Int

    init(folder: URL, limit: Int = 500) {
        self.folder = folder
        self.limit = limit
    }

    /// The words themselves are the key, so other lyrics for the same song never get this translation.
    private func file(for lines: [String], target: String) -> URL {
        let digest = SHA256.hash(data: Data((target + "\n" + lines.joined(separator: "\n")).utf8))
        return folder.appendingPathComponent(digest.map { String(format: "%02x", $0) }.joined() + ".json")
    }

    public func translation(of lines: [String], into target: String) -> [String?]? {
        let file = file(for: lines, target: target)
        guard let data = try? Data(contentsOf: file),
              let saved = try? JSONDecoder().decode([String?].self, from: data), saved.count == lines.count else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return saved
    }

    public func save(_ translation: [String?], of lines: [String], into target: String) {
        guard translation.count == lines.count, let data = try? JSONEncoder().encode(translation) else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: NSNumber(value: 0o700)])
        try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: folder.path)
        let dest = file(for: lines, target: target)
        try? data.write(to: dest, options: .atomic)
        try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: dest.path)
        removeOldest()
    }

    private func removeOldest() {
        let key = URLResourceKey.contentModificationDateKey
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [key]),
              files.count > limit else { return }
        let dated = files.map { ($0, (try? $0.resourceValues(forKeys: [key]).contentModificationDate) ?? .distantPast) }
        for (file, _) in dated.sorted(by: { $0.1 < $1.1 }).prefix(files.count - limit) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
