import Foundation

/// What the desktop widget shows. The app writes it to a folder that the widget, which runs
/// in its own sandbox, is allowed to read.
public struct NowPlayingSnapshot: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let isPlaying: Bool
    public let upNext: [String]

    public init(title: String, artist: String, isPlaying: Bool, upNext: [String]) {
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.upNext = upNext
    }

    public func save(cover: Data?, in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let coverFile = Self.coverFile(in: folder)
        if let cover {
            try cover.write(to: coverFile, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: coverFile)
        }
        try JSONEncoder().encode(self).write(to: Self.songFile(in: folder), options: .atomic)
    }

    public static func load(from folder: URL) -> NowPlayingSnapshot? {
        guard let data = try? Data(contentsOf: songFile(in: folder)) else { return nil }
        return try? JSONDecoder().decode(NowPlayingSnapshot.self, from: data)
    }

    public static func cover(in folder: URL) -> Data? {
        try? Data(contentsOf: coverFile(in: folder))
    }

    public static func clear(_ folder: URL) {
        try? FileManager.default.removeItem(at: folder)
    }

    private static func songFile(in folder: URL) -> URL { folder.appendingPathComponent("now-playing.json") }
    private static func coverFile(in folder: URL) -> URL { folder.appendingPathComponent("cover.jpg") }
}

public enum KresWidgetLink {
    public static var kind: String { KresEnvironment.current.widgetKind }

    /// Must match the folder the widget's entitlement allows, in Scripts/widget.entitlements
    /// (templated per KRES_ENV by Scripts/assemble-app.sh).
    /// Asks for the real home folder, because the widget's own is inside its sandbox.
    public static var folder: URL {
        folder(for: .current)
    }

    public static func folder(for environment: KresEnvironment) -> URL {
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/\(environment.appFolderName)/widget")
    }
}

/// What the widget's buttons ask the app to do, sent as a notification between processes.
public enum PlayerCommand: String, CaseIterable, Sendable {
    case playPause, next, previous

    public var notification: Notification.Name {
        notification(for: .current)
    }

    public func notification(for environment: KresEnvironment) -> Notification.Name {
        .init("\(environment.commandPrefix).\(rawValue)")
    }
}
