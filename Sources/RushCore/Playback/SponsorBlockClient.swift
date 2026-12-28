import Foundation
import os

private let sponsorLog = Logger(subsystem: "com.kresmusic", category: "SponsorBlock")

/// A single skippable segment reported by SponsorBlock (e.g. intro, outro, non-music).
public struct SponsorBlockSegment: Codable, Equatable, Sendable, Identifiable {
    public let uuid: String
    public let category: String
    public let startTime: TimeInterval
    public let endTime: TimeInterval

    public var id: String { uuid }

    public init(uuid: String, category: String, startTime: TimeInterval, endTime: TimeInterval) {
        self.uuid = uuid
        self.category = category
        self.startTime = startTime
        self.endTime = endTime
    }

    public func contains(_ time: TimeInterval) -> Bool {
        time >= startTime && time < endTime - 0.25
    }

    private enum CodingKeys: String, CodingKey {
        case uuid = "UUID"
        case category
        case segment
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.uuid = try container.decode(String.self, forKey: .uuid)
        self.category = try container.decode(String.self, forKey: .category)
        let bounds = try container.decode([Double].self, forKey: .segment)
        guard bounds.count == 2, bounds[0].isFinite, bounds[1].isFinite, bounds[1] > bounds[0] else {
            throw DecodingError.dataCorruptedError(
                forKey: .segment,
                in: container,
                debugDescription: "Expected [start, end] with end > start"
            )
        }
        self.startTime = bounds[0]
        self.endTime = bounds[1]
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(uuid, forKey: .uuid)
        try container.encode(category, forKey: .category)
        try container.encode([startTime, endTime], forKey: .segment)
    }
}

/// Public SponsorBlock REST client (https://wiki.sponsor.ajay.app/w/API_Docs).
/// Routes all requests through ``ProxiedSession``, skips local/Subsonic tracks,
/// caches results in memory per video ID, and returns `[]` quietly on 404 or network errors.
public actor SponsorBlockClient {
    public static let shared = SponsorBlockClient()
    public static let defaultCategories: [String] = [
        "sponsor", "intro", "outro", "interaction", "selfpromo", "music_offtopic"
    ]

    public typealias Loader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let loader: Loader
    private let categories: [String]
    private var cache: [String: [SponsorBlockSegment]] = [:]
    private var cacheOrder: [String] = []
    private let maxCachedVideos = 128

    public init(
        categories: [String] = defaultCategories,
        loader: Loader? = nil
    ) {
        self.categories = categories
        self.loader = loader ?? { try await ProxiedSession.shared.data(for: $0) }
    }

    /// Returns cached or freshly fetched skip segments for a YouTube video ID.
    /// Non-YouTube IDs (`local:`, `subsonic:`) always return `[]` with zero network traffic.
    public func segments(for videoId: String) async -> [SponsorBlockSegment] {
        guard !videoId.isEmpty,
              !videoId.hasPrefix(LocalFiles.idPrefix),
              !videoId.hasPrefix(SubsonicFiles.idPrefix) else {
            return []
        }
        if let cached = cache[videoId] {
            return cached
        }
        guard let url = Self.skipSegmentsURL(videoId: videoId, categories: categories) else {
            return []
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("KresMusic", forHTTPHeaderField: "User-Agent")

        let fetched: [SponsorBlockSegment]
        do {
            let (data, response) = try await loader(request)
            guard let http = response as? HTTPURLResponse else { return [] }
            if http.statusCode == 404 {
                fetched = []
            } else if (200..<300).contains(http.statusCode) {
                do {
                    fetched = try JSONDecoder().decode([SponsorBlockSegment].self, from: data)
                        .sorted { $0.startTime < $1.startTime }
                } catch {
                    sponsorLog.debug("SponsorBlock decode failed for \(videoId, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    return []
                }
            } else {
                sponsorLog.debug("SponsorBlock HTTP \(http.statusCode) for \(videoId, privacy: .public)")
                return []
            }
        } catch {
            sponsorLog.debug("SponsorBlock request failed for \(videoId, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return []
        }
        store(fetched, for: videoId)
        return fetched
    }

    public func clearCache() {
        cache.removeAll()
        cacheOrder.removeAll()
    }

    public static func skipSegmentsURL(videoId: String, categories: [String] = defaultCategories) -> URL? {
        guard var components = URLComponents(string: "https://sponsor.ajay.app/api/skipSegments"),
              let categoriesData = try? JSONEncoder().encode(categories),
              let categoriesJSON = String(data: categoriesData, encoding: .utf8) else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "videoID", value: videoId),
            URLQueryItem(name: "categories", value: categoriesJSON)
        ]
        return components.url
    }

    private func store(_ segments: [SponsorBlockSegment], for videoId: String) {
        if cache[videoId] == nil {
            cacheOrder.append(videoId)
            if cacheOrder.count > maxCachedVideos {
                let evicted = cacheOrder.removeFirst()
                cache.removeValue(forKey: evicted)
            }
        }
        cache[videoId] = segments
    }
}
