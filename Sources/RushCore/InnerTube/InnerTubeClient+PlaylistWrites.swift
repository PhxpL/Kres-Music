import Foundation

public enum PlaylistWriteError: Error, Equatable, LocalizedError {
    case notSignedIn
    case noSongs
    case notCreated

    public var errorDescription: String? {
        switch self {
        case .notSignedIn: return String(localized: "Sign in to YouTube Music to save playlists.")
        case .noSongs: return String(localized: "There are no songs to put in the playlist.")
        case .notCreated: return String(localized: "YouTube Music did not create the playlist.")
        }
    }
}

/// Calls that change the user's account. Like the rest of InnerTube they are undocumented,
/// so they are kept together here to be easy to fix when YouTube changes them.
extension InnerTubeClient {
    /// Creates a private playlist holding `videoIds` in order and returns its id.
    /// One request creates and fills it, so no second step can leave it empty.
    public func createPlaylist(
        title: String,
        description: String = "",
        videoIds: [String],
        session: YouTubeSession? = nil
    ) async throws -> String {
        var seen = Set<String>()
        let songs = videoIds.filter { seen.insert($0).inserted }
        guard !songs.isEmpty else { throw PlaylistWriteError.noSongs }

        var account = session
        if account == nil {
            account = await YouTubeAuthManager.shared.currentSession
        }
        guard let account, YouTubeAuthManager.authHeaders(for: account)["Authorization"] != nil else {
            throw PlaylistWriteError.notSignedIn
        }

        // YouTube refuses angle brackets, and titles over 150 characters.
        let name = String(Self.withoutAngleBrackets(title).prefix(150))
        let json = try await post(
            endpoint: "playlist/create",
            body: [
                "title": name.isEmpty ? "Imported album" : name,
                "description": Self.withoutAngleBrackets(description),
                "privacyStatus": "PRIVATE",
                "videoIds": songs
            ],
            sessionOverride: account
        )
        guard let id = json["playlistId"] as? String, !id.isEmpty else { throw PlaylistWriteError.notCreated }
        return id
    }

    /// A playlist that was just created reads as empty for a while. Waits until it has
    /// songs, so it is not opened blank. False if it still had none after `attempts`.
    @discardableResult
    public static func waitForSongs(
        attempts: Int = 10,
        pause: Duration = .seconds(2),
        fetch: @Sendable () async throws -> PlaylistDetail
    ) async -> Bool {
        for attempt in 1...max(1, attempts) {
            if let detail = try? await fetch(), !detail.tracks.isEmpty { return true }
            guard attempt < attempts, (try? await Task.sleep(for: pause)) != nil else { break }
        }
        return false
    }

    private static func withoutAngleBrackets(_ text: String) -> String {
        text.filter { $0 != "<" && $0 != ">" }.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
