import Foundation
import os

/// The files behind the songs in Local Library. A song's id says nothing about where its file is,
/// so the path never reaches the web remote, the history or YouTube.
public enum LocalFiles {
    public static let idPrefix = "local:"

    private static let files = OSAllocatedUnfairLock(initialState: [String: URL]())

    public static func register(_ found: [String: URL]) {
        files.withLock { $0.merge(found) { _, new in new } }
    }

    static func url(for id: String) -> URL? {
        files.withLock { $0[id] }
    }
}

public extension Track {
    /// From a file on this device, so YouTube knows nothing about it.
    var isLocalFile: Bool { id.hasPrefix(LocalFiles.idPrefix) }
}

public extension StreamAsset {
    /// Its bitrate and codec are not known, and it does not come from YouTube Music.
    var isLocalFile: Bool { videoId.hasPrefix(LocalFiles.idPrefix) }
}
