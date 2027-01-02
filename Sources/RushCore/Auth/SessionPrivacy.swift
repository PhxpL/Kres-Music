import Foundation

/// Keeps the sign-in in one place: the credential files that signing out deletes.
///
/// Sessions neither save cookies nor, by default, cache replies. Earlier versions did both,
/// which left copies of the sign-in that signing out did not touch.
public enum SessionPrivacy {
    private static let earlierBundleID = "com.rush.player"

    /// Deletes what earlier versions saved. Call before the first request.
    public static func purgeSavedCopies(library: URL, bundleID: String) {
        let paths = [
            "Caches/\(bundleID)/Cache.db",
            "Caches/\(bundleID)/Cache.db-wal",
            "Caches/\(bundleID)/Cache.db-shm",
            "Caches/\(bundleID)/fsCachedData",
            "Caches/\(earlierBundleID)",
            "HTTPStorages/\(bundleID)",
            "HTTPStorages/\(bundleID).binarycookies",
            "HTTPStorages/\(earlierBundleID)",
            "HTTPStorages/\(earlierBundleID).binarycookies"
        ]
        for path in paths {
            try? FileManager.default.removeItem(at: library.appendingPathComponent(path))
        }
    }

    /// The same, for this running app.
    public static func purgeSavedCopies() {
        guard let bundleID = Bundle.main.bundleIdentifier,
              let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else { return }
        HTTPCookieStorage.shared.removeCookies(since: .distantPast)
        purgeSavedCopies(library: library, bundleID: bundleID)
    }
}
