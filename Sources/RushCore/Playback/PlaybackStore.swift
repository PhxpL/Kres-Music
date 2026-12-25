import Foundation

/// The songs in the queue, for the next launch.
public struct SavedQueue: Codable, Equatable, Sendable {
    public let tracks: [Track]
    /// The order from before shuffle was turned on.
    public let unshuffled: [Track]?

    public init(tracks: [Track], unshuffled: [Track]? = nil) {
        self.tracks = tracks
        self.unshuffled = unshuffled
    }
}

/// Where in the queue the listener was. Kept apart from the songs, because it changes all the time.
public struct SavedSpot: Codable, Equatable, Sendable {
    public let trackId: String?
    public let index: Int
    public let position: TimeInterval
    public let isShuffled: Bool
    public let repeatMode: RepeatMode

    public init(trackId: String?, index: Int, position: TimeInterval, isShuffled: Bool, repeatMode: RepeatMode) {
        self.trackId = trackId
        self.index = index
        self.position = position
        self.isShuffled = isShuffled
        self.repeatMode = repeatMode
    }

    /// Finds the song again. The two files are written one after the other, so after a crash they may
    /// not match; then the song counts more than its number, and without the song the queue starts over.
    func place(in tracks: [Track]) -> (index: Int, position: TimeInterval)? {
        guard !tracks.isEmpty else { return nil }
        let found = tracks.indices.contains(index) && tracks[index].id == trackId
            ? index
            : tracks.firstIndex { $0.id == trackId }
        guard let found else { return (0, 0) }
        let length = tracks[found].durationSeconds ?? .infinity
        // A song that was as good as over starts again.
        let isUsable = position.isFinite && position > 0 && position < length - 5
        return (found, isUsable ? position : 0)
    }

    /// A few seconds more of the same song are not worth a write.
    public func isWorthReplacing(with new: SavedSpot) -> Bool {
        trackId != new.trackId || index != new.index || isShuffled != new.isShuffled || repeatMode != new.repeatMode
            || abs(position - new.position) >= 5
    }
}

/// Keeps the queue between launches, in files only this user can read.
public actor PlaybackStore {
    public static let shared = PlaybackStore(folder: AppFolder.url)

    private let queueFile: URL
    private let spotFile: URL
    private var savedRevision: UInt64?

    public init(folder: URL) {
        queueFile = folder.appendingPathComponent("queue.json")
        spotFile = folder.appendingPathComponent("queue-spot.json")
    }

    public func load() -> (queue: SavedQueue, spot: SavedSpot)? {
        guard let queue = read(SavedQueue.self, from: queueFile), let spot = read(SavedSpot.self, from: spotFile) else { return nil }
        return (queue, spot)
    }

    /// Saves can arrive out of order. One about an older queue than the last is dropped.
    public func save(queue: SavedQueue?, revision: UInt64, spot: SavedSpot) {
        if let savedRevision, revision < savedRevision { return }
        if let queue {
            write(queue, to: queueFile)
            savedRevision = revision
        }
        write(spot, to: spotFile)
    }

    private func read<Value: Decodable>(_ type: Value.Type, from file: URL) -> Value? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func write(_ value: some Encodable, to file: URL) {
        do {
            let files = FileManager.default
            try files.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)]
            )
            try JSONEncoder().encode(value).write(to: file, options: .atomic)
            try files.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: file.path)
        } catch {
            // The queue is a convenience: without it the next launch starts empty, as it always did.
        }
    }
}
