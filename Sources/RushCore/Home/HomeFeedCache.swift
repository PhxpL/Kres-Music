import Foundation

/// Non-secret stale-while-revalidate disk + memory cache for the Home feed.
///
/// Stores ONLY Home section/card metadata (`Track` and `PlaylistSummary` values),
/// keyed by the active account/channel id and `YouTubeAuthManager` auth generation.
/// Zero cookies, tokens, passwords, emails, or auth headers are ever persisted.
public actor HomeFeedCache {
    public static let shared = HomeFeedCache(directory: AppFolder.url.appendingPathComponent("home-cache", isDirectory: true))
    public static let defaultMaxAge: TimeInterval = 24 * 60 * 60

    private static let fileName = "home-feed.json"
    private static let maxSections = 12
    private static let maxItemsPerSection = 24

    public nonisolated let directoryURL: URL
    public nonisolated let fileURL: URL

    private var memoryEntry: CachedEntry?
    private var didLoadFromDisk = false

    public init(directory: URL) {
        self.directoryURL = directory
        self.fileURL = directory.appendingPathComponent(Self.fileName)
    }

    public func load(
        accountId: String?,
        authGeneration: UInt64,
        maxAge: TimeInterval = HomeFeedCache.defaultMaxAge,
        now: Date = Date()
    ) -> [HomeSection]? {
        if memoryEntry == nil && !didLoadFromDisk {
            memoryEntry = readFromDisk()
            didLoadFromDisk = true
        }
        guard let entry = memoryEntry else { return nil }
        guard entry.accountId == accountId, entry.authGeneration == authGeneration else {
            return nil
        }
        let age = now.timeIntervalSince(entry.savedAt)
        guard age >= -60, age <= maxAge else {
            wipe()
            return nil
        }
        let sections = entry.sections.map { $0.toModel() }
        return sections.isEmpty ? nil : sections
    }

    public func save(
        sections: [HomeSection],
        accountId: String?,
        authGeneration: UInt64,
        now: Date = Date()
    ) {
        let trimmed = sections.prefix(Self.maxSections).compactMap { section -> CachedSection? in
            let items = section.items.prefix(Self.maxItemsPerSection).map(CachedItem.init(from:))
            guard !items.isEmpty else { return nil }
            return CachedSection(id: section.id, title: section.title, items: Array(items))
        }
        guard !trimmed.isEmpty else {
            wipe()
            return
        }
        let entry = CachedEntry(
            accountId: accountId,
            authGeneration: authGeneration,
            savedAt: now,
            sections: trimmed
        )
        memoryEntry = entry
        didLoadFromDisk = true
        writeToDisk(entry)
    }

    /// Immediately clears both in-memory and on-disk Home cache.
    public func wipe() {
        memoryEntry = nil
        didLoadFromDisk = true
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - Persistence (0700 dir / 0600 file / excluded from backup)

    private func readFromDisk() -> CachedEntry? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(CachedEntry.self, from: data)
    }

    private func writeToDisk(_ entry: CachedEntry) {
        do {
            let files = FileManager.default
            try files.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)]
            )
            try? files.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: directoryURL.path)
            Self.excludeFromBackup(directoryURL)

            let data = try JSONEncoder().encode(entry)
            let tmp = directoryURL.appendingPathComponent(".\(Self.fileName).tmp-\(UUID().uuidString)")
            guard files.createFile(
                atPath: tmp.path,
                contents: data,
                attributes: [.posixPermissions: NSNumber(value: 0o600)]
            ) else {
                return
            }
            Self.excludeFromBackup(tmp)

            if files.fileExists(atPath: fileURL.path) {
                _ = try files.replaceItemAt(fileURL, withItemAt: tmp)
            } else {
                try files.moveItem(at: tmp, to: fileURL)
            }
            try? files.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: fileURL.path)
            Self.excludeFromBackup(fileURL)
        } catch {
            // Non-fatal convenience cache.
        }
    }

    private static func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }
}

// MARK: - Non-Secret Codable Representation

private struct CachedEntry: Codable {
    let accountId: String?
    let authGeneration: UInt64
    let savedAt: Date
    let sections: [CachedSection]
}

private struct CachedSection: Codable {
    let id: String
    let title: String
    let items: [CachedItem]

    func toModel() -> HomeSection {
        HomeSection(id: id, title: title, items: items.map { $0.toModel() })
    }
}

private enum CachedItem: Codable {
    case track(Track)
    case playlist(PlaylistSummary)

    init(from item: HomeItem) {
        switch item {
        case .track(let track): self = .track(track)
        case .playlist(let playlist): self = .playlist(playlist)
        }
    }

    func toModel() -> HomeItem {
        switch self {
        case .track(let track): return .track(track)
        case .playlist(let playlist): return .playlist(playlist)
        }
    }
}
