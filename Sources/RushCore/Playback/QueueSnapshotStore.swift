import Foundation
import os

private let sessionLog = Logger(subsystem: "com.kresmusic", category: "QueueSnapshotStore")

/// A saved ephemeral listening session holding a mixed queue (YouTube Music, Local, or Subsonic)
/// plus exact position and playback mode without creating a permanent streaming playlist.
public struct QueueSnapshot: Sendable, Codable, Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let tracks: [Track]
    public let currentIndex: Int
    public let positionSeconds: TimeInterval
    public let isShuffleEnabled: Bool
    public let repeatMode: RepeatMode
    public let savedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        tracks: [Track],
        currentIndex: Int,
        positionSeconds: TimeInterval,
        isShuffleEnabled: Bool,
        repeatMode: RepeatMode,
        savedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.tracks = tracks
        self.currentIndex = currentIndex
        self.positionSeconds = positionSeconds
        self.isShuffleEnabled = isShuffleEnabled
        self.repeatMode = repeatMode
        self.savedAt = savedAt
    }
}

/// Bounded, owner-only local store for named queue snapshots / listening sessions.
/// Stores zero credentials, cookies, or tokens and excludes files from backups.
public actor QueueSnapshotStore {
    public static let shared = QueueSnapshotStore()

    public static let maxSessions = 20
    public static let maxTracksPerSession = 200
    public static let maxNameLength = 80

    private let directory: URL
    private let fileURL: URL
    private var loaded = false
    private var sessions: [QueueSnapshot] = []

    public init(directory: URL? = nil) {
        let dir = directory ?? AppFolder.url.appendingPathComponent("sessions", isDirectory: true)
        self.directory = dir
        self.fileURL = dir.appendingPathComponent("queue-snapshots.json")
    }

    public func list() -> [QueueSnapshot] {
        ensureLoaded()
        return sessions
    }

    @discardableResult
    public func save(
        name: String,
        tracks: [Track],
        currentIndex: Int,
        positionSeconds: TimeInterval,
        isShuffleEnabled: Bool,
        repeatMode: RepeatMode,
        now: Date = Date()
    ) -> QueueSnapshot? {
        ensureLoaded()
        let cappedTracks = Array(tracks.prefix(Self.maxTracksPerSession))
        guard !cappedTracks.isEmpty else { return nil }

        let sanitizedName = TrackMomentsStore.sanitize(name, maxLength: Self.maxNameLength)
        let finalName = sanitizedName.isEmpty ? "Session" : sanitizedName
        let clampedIndex = min(max(0, currentIndex), cappedTracks.count - 1)
        let clampedPosition = (positionSeconds.isFinite && positionSeconds >= 0) ? positionSeconds : 0

        let snapshot = QueueSnapshot(
            name: finalName,
            tracks: cappedTracks,
            currentIndex: clampedIndex,
            positionSeconds: clampedPosition,
            isShuffleEnabled: isShuffleEnabled,
            repeatMode: repeatMode,
            savedAt: now
        )

        sessions.insert(snapshot, at: 0)
        if sessions.count > Self.maxSessions {
            sessions.removeLast(sessions.count - Self.maxSessions)
        }
        persist()
        return snapshot
    }

    public func remove(id: UUID) {
        ensureLoaded()
        let before = sessions.count
        sessions.removeAll { $0.id == id }
        if sessions.count != before {
            persist()
        }
    }

    public func wipeAll() {
        sessions = []
        loaded = true
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([QueueSnapshot].self, from: data) else {
            return
        }
        sessions = decoded
    }

    private func persist() {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(sessions)
            let tmpURL = directory.appendingPathComponent(".queue-snapshots-\(UUID().uuidString).tmp")
            defer { try? fm.removeItem(at: tmpURL) }
            try data.write(to: tmpURL, options: [])
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmpURL.path)
            if fm.fileExists(atPath: fileURL.path) {
                _ = try fm.replaceItemAt(fileURL, withItemAt: tmpURL)
            } else {
                try fm.moveItem(at: tmpURL, to: fileURL)
            }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableURL = fileURL
            try? mutableURL.setResourceValues(values)
        } catch {
            sessionLog.debug("Failed to persist queue snapshots: \(error.localizedDescription, privacy: .public)")
        }
    }
}
