import Foundation
import os

private let momentsLog = Logger(subsystem: "com.kresmusic", category: "TrackMomentsStore")

/// A single-point timestamp bookmark on any track (YouTube Music, Local, or Subsonic).
public struct TrackMoment: Sendable, Codable, Identifiable, Equatable {
    public let id: UUID
    public let trackId: String
    public let timestampSeconds: TimeInterval
    public let note: String
    public let lyricSnippet: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        trackId: String,
        timestampSeconds: TimeInterval,
        note: String = "",
        lyricSnippet: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.trackId = trackId
        self.timestampSeconds = timestampSeconds
        self.note = note
        self.lyricSnippet = lyricSnippet
        self.createdAt = createdAt
    }
}

private struct TrackMomentsEnvelope: Codable {
    var order: [String]
    var byTrack: [String: [TrackMoment]]
}

/// Bounded, owner-only local store for per-track timestamped moments.
/// Stores zero credentials, cookies, or tokens and excludes files from backups.
public actor TrackMomentsStore {
    public static let shared = TrackMomentsStore()

    public static let maxTracks = 100
    public static let maxMomentsPerTrack = 24
    public static let maxNoteLength = 160
    public static let maxLyricSnippetLength = 160
    private static let maxTrackIdLength = 256

    private let directory: URL
    private let fileURL: URL
    private var loaded = false
    private var envelope = TrackMomentsEnvelope(order: [], byTrack: [:])

    public init(directory: URL? = nil) {
        let dir = directory ?? AppFolder.url.appendingPathComponent("moments", isDirectory: true)
        self.directory = dir
        self.fileURL = dir.appendingPathComponent("track-moments.json")
    }

    public func moments(for trackId: String) -> [TrackMoment] {
        ensureLoaded()
        return envelope.byTrack[trackId] ?? []
    }

    @discardableResult
    public func add(
        trackId: String,
        at timestampSeconds: TimeInterval,
        note: String = "",
        lyricSnippet: String? = nil,
        now: Date = Date()
    ) -> TrackMoment? {
        ensureLoaded()
        let cleanTrackId = trackId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTrackId.isEmpty, cleanTrackId.count <= Self.maxTrackIdLength,
              timestampSeconds.isFinite, timestampSeconds >= 0 else {
            return nil
        }

        let cleanNote = Self.sanitize(note, maxLength: Self.maxNoteLength)
        let cleanLyric = lyricSnippet
            .map { Self.sanitize($0, maxLength: Self.maxLyricSnippetLength) }
            .flatMap { $0.isEmpty ? nil : $0 }

        let moment = TrackMoment(
            trackId: cleanTrackId,
            timestampSeconds: timestampSeconds,
            note: cleanNote,
            lyricSnippet: cleanLyric,
            createdAt: now
        )

        var list = envelope.byTrack[cleanTrackId] ?? []
        list.append(moment)
        list.sort {
            if $0.timestampSeconds == $1.timestampSeconds {
                return $0.createdAt < $1.createdAt
            }
            return $0.timestampSeconds < $1.timestampSeconds
        }
        if list.count > Self.maxMomentsPerTrack {
            list.removeFirst(list.count - Self.maxMomentsPerTrack)
        }

        envelope.byTrack[cleanTrackId] = list
        envelope.order.removeAll { $0 == cleanTrackId }
        envelope.order.append(cleanTrackId)
        while envelope.order.count > Self.maxTracks {
            let evicted = envelope.order.removeFirst()
            envelope.byTrack.removeValue(forKey: evicted)
        }

        persist()
        return moment
    }

    public func remove(trackId: String, momentId: UUID) {
        ensureLoaded()
        guard var list = envelope.byTrack[trackId] else { return }
        list.removeAll { $0.id == momentId }
        if list.isEmpty {
            envelope.byTrack.removeValue(forKey: trackId)
            envelope.order.removeAll { $0 == trackId }
        } else {
            envelope.byTrack[trackId] = list
        }
        persist()
    }

    public func clear(trackId: String) {
        ensureLoaded()
        guard envelope.byTrack.removeValue(forKey: trackId) != nil else { return }
        envelope.order.removeAll { $0 == trackId }
        persist()
    }

    public func wipeAll() {
        envelope = TrackMomentsEnvelope(order: [], byTrack: [:])
        loaded = true
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(TrackMomentsEnvelope.self, from: data) else {
            return
        }
        envelope = decoded
    }

    private func persist() {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(envelope)
            let tmpURL = directory.appendingPathComponent(".track-moments-\(UUID().uuidString).tmp")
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
            momentsLog.debug("Failed to persist track moments: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func sanitize(_ raw: String, maxLength: Int) -> String {
        let stripped = raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        let trimmed = String(String.UnicodeScalarView(stripped)).trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= maxLength { return trimmed }
        return String(trimmed.prefix(maxLength))
    }
}
