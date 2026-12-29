import Foundation
import os

private let updateLog = Logger(subsystem: "com.kresmusic", category: "UpdateChecker")

public struct AppRelease: Sendable, Equatable {
    public let version: String
    public let page: URL

    public init(version: String, page: URL) {
        self.version = version
        self.page = page
    }
}

/// Asks GitHub which release is the latest. Nothing about the person or their Mac is sent,
/// and nothing is downloaded: the app only offers a link to the release page.
public struct UpdateChecker: Sendable {
    public typealias Load = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public enum Failure: Error { case unavailable }

    private static let latest = URL(string: "https://api.github.com/repos/PhxpL/Kres-Music/releases/latest")!
    private static let releasePath = "/PhxpL/Kres-Music/releases/"

    private let load: Load

    public init(load: Load? = nil) {
        self.load = load ?? { try await ProxiedSession.shared.data(for: $0) }
    }

    /// The latest release if it is newer than `current`, otherwise nil.
    public func newerRelease(than current: String) async throws -> AppRelease? {
        var request = URLRequest(url: Self.latest)
        request.setValue("KresMusic", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await load(request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure.unavailable
        }
        let answer: Answer
        do {
            answer = try JSONDecoder().decode(Answer.self, from: data)
        } catch {
            updateLog.debug("Failed to decode GitHub release payload: \(error.localizedDescription, privacy: .public)")
            throw Failure.unavailable
        }
        // The page is opened in the browser, so it has to be the project's own.
        guard answer.page.scheme == "https", answer.page.host() == "github.com",
              answer.page.path().hasPrefix(Self.releasePath) else {
            updateLog.debug("Rejected unexpected release URL host or path")
            throw Failure.unavailable
        }

        guard Self.isNewer(answer.tag, than: current) else { return nil }
        let version = answer.tag.hasPrefix("v") ? String(answer.tag.dropFirst()) : answer.tag
        return AppRelease(version: version, page: answer.page)
    }

    /// Compares the numbers only, so "v1.2.0-hotfix" counts as 1.2.0.
    public static func isNewer(_ tag: String, than current: String) -> Bool {
        guard var new = numbers(tag), var old = numbers(current) else { return false }
        let count = max(new.count, old.count)
        new += Array(repeating: 0, count: count - new.count)
        old += Array(repeating: 0, count: count - old.count)
        return old.lexicographicallyPrecedes(new)
    }

    private static func numbers(_ version: String) -> [Int]? {
        let core = version.drop { $0 == "v" }.prefix { $0 != "-" && $0 != "+" }
        let parts = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        return parts.contains(nil) ? nil : parts.compactMap(\.self)
    }

    private struct Answer: Decodable {
        let tag: String
        let page: URL

        private enum CodingKeys: String, CodingKey {
            case tag = "tag_name", page = "html_url"
        }
    }
}
