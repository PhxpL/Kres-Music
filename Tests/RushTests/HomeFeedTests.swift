import Foundation
import Testing
@testable import RushCore

@Suite("Endless Home")
struct HomeFeedTests {
    @Test("YouTube's own Home rows come first, page by page")
    func ownPagesFirst() async throws {
        let feed = HomeFeed(source: .fake(pages: [["A", "B"], ["C"], ["D"]]))
        #expect(try await feed.start().map(\.title) == ["A", "B"])
        #expect(try await feed.more().map(\.title) == ["C"])
        #expect(try await feed.more().map(\.title) == ["D"])
    }

    @Test("After the last page it goes on with mixes of favourites and with moods")
    func continuesAfterLastPage() async throws {
        let feed = HomeFeed(
            source: .fake(pages: [["A"]], moods: ["Chill": ["Unwind", "Yoga"], "Party": ["Dance"]]),
            favorites: [song("fav", artist: "Me")],
            order: { $0 }
        )
        _ = try await feed.start()
        let rows = try await feed.more()
        #expect(rows.contains { $0.title.contains("fav") })
        #expect(rows.contains { $0.title == "Chill · Unwind" })
        #expect(rows.contains { $0.title == "Party · Dance" })
    }

    @Test("It never ends and never repeats a song or playlist")
    func neverEndsNorRepeats() async throws {
        let feed = HomeFeed(source: .fake(pages: [["A"]], moods: ["Chill": ["Unwind", "Yoga"], "Party": ["Dance"]]))
        var rows = try await feed.start()
        for _ in 0..<60 {
            let next = try await feed.more()
            #expect(!next.isEmpty)
            rows += next
        }
        let ids = rows.flatMap(\.items).map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("A favourite starts at most one mix")
    func eachSeedOnce() async throws {
        let feed = HomeFeed(source: .fake(pages: [["A"]]), favorites: [song("fav", artist: "Me")])
        var titles = try await feed.start().map(\.title)
        for _ in 0..<20 { titles += try await feed.more().map(\.title) }
        #expect(titles.filter { $0.hasSuffix(" fav") }.count == 1)
    }

    @Test("Rows with almost nothing new are left out")
    func skipsThinRows() async throws {
        let source = HomeFeed.Source(
            page: { _ in ([section("A", (0..<20).map { song("s\($0)", artist: "a\($0)") })], nil) },
            moods: { [] },
            moodRows: { _ in [] },
            mix: { _ in (0..<21).map { song("s\($0)", artist: "a\($0)") } }
        )
        let feed = HomeFeed(source: source)
        _ = try await feed.start()
        #expect(try await feed.more().isEmpty)
    }

    @Test("Offline, it reports the problem and can go on later from the same place")
    func recoversFromFailure() async throws {
        let isOffline = Flag()
        let working = HomeFeed.Source.fake(pages: [["A"], ["B"]])
        let feed = HomeFeed(source: HomeFeed.Source(
            page: { token in
                if await isOffline.isOn { throw URLError(.notConnectedToInternet) }
                return try await working.page(token)
            },
            moods: working.moods, moodRows: working.moodRows, mix: working.mix
        ))
        _ = try await feed.start()
        await isOffline.set(true)
        await #expect(throws: URLError.self) { try await feed.more() }
        await isOffline.set(false)
        #expect(try await feed.more().map(\.title) == ["B"])
    }
}

@Suite("Home pages from YouTube Music")
struct HomePageParsingTests {
    @Test("The next page's token is read from the first page and from later ones")
    func continuationToken() {
        let next: [String: Any] = ["continuations": [["nextContinuationData": ["continuation": "TOKEN"]]]]
        let first: [String: Any] = ["contents": ["singleColumnBrowseResultsRenderer": ["tabs": [
            ["tabRenderer": ["content": ["sectionListRenderer": next]]]
        ]]]]
        #expect(InnerTubeParser.parseHomeContinuation(first) == "TOKEN")
        #expect(InnerTubeParser.parseHomeContinuation(["continuationContents": ["sectionListContinuation": next]]) == "TOKEN")
        #expect(InnerTubeParser.parseHomeContinuation(["contents": [:]]) == nil)
    }

    @Test("Moods and genres keep their name and address")
    func moods() {
        let json: [String: Any] = ["contents": ["singleColumnBrowseResultsRenderer": ["tabs": [["tabRenderer": ["content": ["sectionListRenderer": ["contents": [
            ["gridRenderer": ["items": [["musicNavigationButtonRenderer": [
                "buttonText": ["runs": [["text": "Chill"]]],
                "clickCommand": ["browseEndpoint": ["browseId": "FEmusic_moods_and_genres_category", "params": "abc"]]
            ]]]]]
        ]]]]]]]]]
        #expect(InnerTubeParser.parseMoods(json) == [MoodCategory(title: "Chill", browseId: "FEmusic_moods_and_genres_category", params: "abc")])
    }

    @Test("Some moods list playlists in a grid instead of a row")
    func gridRows() {
        let playlist: [String: Any] = ["musicTwoRowItemRenderer": [
            "title": ["runs": [["text": "Hits"]]],
            "navigationEndpoint": ["browseEndpoint": ["browseId": "VLRD1"]]
        ]]
        let json: [String: Any] = ["contents": ["singleColumnBrowseResultsRenderer": ["tabs": [["tabRenderer": ["content": ["sectionListRenderer": ["contents": [
            ["gridRenderer": ["header": ["gridHeaderRenderer": ["title": ["runs": [["text": "Hits of 2021"]]]]], "items": [playlist]]]
        ]]]]]]]]]
        let sections = InnerTubeParser.parseMoodSections(json)
        #expect(sections.map(\.title) == ["Hits of 2021"])
        #expect(sections.first?.items.count == 1)
    }

    @Test("Lyrics are found in any language")
    func lyricsTabInThai() {
        func tab(_ title: String, _ browseId: String) -> [String: Any] {
            ["tabRenderer": ["title": title, "endpoint": ["browseEndpoint": ["browseId": browseId]]]]
        }
        let json: [String: Any] = ["contents": ["singleColumnMusicWatchNextResultsRenderer": ["tabbedRenderer": [
            "watchNextTabbedResultsRenderer": ["tabs": [tab("เนื้อเพลง", "MPLYt_abc"), tab("ที่เกี่ยวข้อง", "MPTRt_abc")]]
        ]]]]
        #expect(InnerTubeParser.parseNextQueue(json).1 == "MPLYt_abc")
    }

    @Test("YouTube Music is asked in a language it knows", arguments: [
        ("th", "th"), ("pt-BR", "pt"), ("zh-Hans", "zh-CN"), ("zh-Hant", "zh-TW"), ("zh-TW", "zh-TW"), ("en-GB", "en")
    ])
    func interfaceLanguage(_ language: String, _ expected: String) {
        #expect(InnerTubeClient.interfaceLanguage(for: Locale.Language(identifier: language)) == expected)
    }

    @Test("The word for Song or Video is not taken for an artist in any language")
    func typeLabelIsNoArtist() {
        func row(_ runs: [[String: Any]]) -> [String: Any] {
            ["contents": ["singleColumnBrowseResultsRenderer": ["tabs": [["tabRenderer": ["content": ["sectionListRenderer": ["contents": [
                ["musicShelfRenderer": ["contents": [["musicTwoRowItemRenderer": [
                    "title": ["runs": [["text": "T"]]],
                    "navigationEndpoint": ["watchEndpoint": ["videoId": "abcdefghijk"]],
                    "subtitle": ["runs": runs]
                ]]]]]
            ]]]]]]]]]
        }
        let artist: [String: Any] = ["text": "โจอี้", "navigationEndpoint": ["browseEndpoint": ["browseId": "UC123"]]]
        let dot: [String: Any] = ["text": " • "]
        for runs in [
            [["text": "เพลง"], dot, artist],
            [["text": "วิดีโอ"], dot, artist, dot, ["text": "ดู 12 ล้าน ครั้ง"]],
            [["text": "เพลง"], dot, ["text": "โจอี้"], dot, ["text": "3:45"]]
        ] {
            guard case .track(let track)? = InnerTubeParser.parseHomeSections(row(runs)).first?.items.first else {
                Issue.record("no track")
                continue
            }
            #expect(track.artists.map(\.name) == ["โจอี้"])
        }
    }
}

private actor Flag {
    var isOn = false
    func set(_ value: Bool) { isOn = value }
}

private func song(_ id: String, artist: String) -> Track {
    Track(id: id, title: id, artists: [ArtistRef(name: artist)])
}

private func section(_ title: String, _ songs: [Track]) -> HomeSection {
    HomeSection(title: title, items: songs.map(HomeItem.track))
}

private extension HomeFeed.Source {
    /// Every mix and every row holds songs of its own, plus a few that others also have.
    static func fake(pages: [[String]], moods: [String: [String]] = [:]) -> HomeFeed.Source {
        HomeFeed.Source(
            page: { token in
                let index = token.flatMap(Int.init) ?? 0
                let rows = pages[index].map { name in section(name, (0..<6).map { song("\(name)\($0)", artist: "\(name)\($0)") }) }
                return (rows, index + 1 < pages.count ? String(index + 1) : nil)
            },
            moods: { moods.keys.sorted().map { MoodCategory(title: $0, browseId: $0, params: nil) } },
            moodRows: { mood in
                (moods[mood.title] ?? []).map { name in
                    HomeSection(title: name, items: (0..<8).map { .playlist(PlaylistSummary(id: "\(name)\($0)", title: name, subtitle: nil, artworkURL: nil, isAlbum: false)) })
                }
            },
            mix: { seed in
                [seed] + (0..<10).map { song("common\($0)", artist: "common") } + (0..<12).map { song("\(seed.id)-\($0)", artist: "\(seed.id)-\($0)") }
            }
        )
    }
}
