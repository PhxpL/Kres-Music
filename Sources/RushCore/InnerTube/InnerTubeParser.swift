import Foundation

enum InnerTubeParser {
    private static let ignoredSearchKeys: Set<String> = [
        "responseContext",
        "frameworkUpdates",
        "topbar",
        "loggingContext",
        "trackingParams",
        "clickTrackingParams",
        "menu",
        "thumbnail",
        "thumbnailRenderer",
        "overlay",
        "badges"
    ]

    // MARK: - Home / Explore

    static func parseHomeSections(_ json: [String: Any]) -> [HomeSection] {
        var shelves: [[String: Any]] = []
        let sectionContents = browseSectionContents(json)
        if !sectionContents.isEmpty {
            collectShelves(from: sectionContents, into: &shelves)
        } else {
            shelves = findAllDictionaries(
                forKeys: ["musicCarouselShelfRenderer", "musicShelfRenderer"],
                in: json,
                stopAtMatch: true
            )
        }

        var sections: [HomeSection] = []
        sections.reserveCapacity(shelves.count)
        for shelf in shelves {
            let title = extractText(shelf.dict("header")?.dict("musicCarouselShelfBasicHeaderRenderer")?["title"])
                ?? extractText(shelf["title"])
                ?? "Recommended"
            guard let contents = shelf["contents"] as? [[String: Any]] else { continue }
            let items = homeItems(contents)
            if !items.isEmpty {
                sections.append(HomeSection(title: title, items: items))
            }
        }
        return sections
    }

    private static func homeItems(_ contents: [[String: Any]]) -> [HomeItem] {
        contents.compactMap { entry in
            if let twoRow = entry["musicTwoRowItemRenderer"] as? [String: Any] {
                return parseTwoRowItem(twoRow)
            }
            return (entry["musicResponsiveListItemRenderer"] as? [String: Any])
                .flatMap(parseResponsiveTrack)
                .map(HomeItem.track)
        }
    }

    static func parseHomeContinuation(_ json: [String: Any]) -> String? {
        let tabs = json.dict("contents")?.dict("singleColumnBrowseResultsRenderer")?["tabs"] as? [[String: Any]]
        let list = tabs?.lazy.compactMap { $0.dict("tabRenderer")?.dict("content")?.dict("sectionListRenderer") }.first
            ?? json.dict("continuationContents")?.dict("sectionListContinuation")
        return (list?["continuations"] as? [[String: Any]])?.first?.dict("nextContinuationData")?["continuation"] as? String
    }

    // MARK: - Moods & Genres

    static func parseMoods(_ json: [String: Any]) -> [MoodCategory] {
        findAllDictionaries(forKeys: ["musicNavigationButtonRenderer"], in: json, stopAtMatch: true).compactMap { button in
            guard let title = extractText(button["buttonText"]),
                  let address = button.dict("clickCommand")?.dict("browseEndpoint"),
                  let browseId = address["browseId"] as? String else { return nil }
            return MoodCategory(title: title, browseId: browseId, params: address["params"] as? String)
        }
    }

    /// Most moods have rows; a few have grids with a heading instead.
    static func parseMoodSections(_ json: [String: Any]) -> [HomeSection] {
        let grids = browseSectionContents(json).compactMap { $0["gridRenderer"] as? [String: Any] }.compactMap { grid -> HomeSection? in
            guard let title = extractText(grid.dict("header")?.dict("gridHeaderRenderer")?["title"]),
                  let entries = grid["items"] as? [[String: Any]] else { return nil }
            let items = homeItems(entries)
            return items.isEmpty ? nil : HomeSection(title: title, items: items)
        }
        return parseHomeSections(json) + grids
    }

    // MARK: - Grid Playlists

    static func parseGridPlaylists(_ json: [String: Any]) -> [PlaylistSummary] {
        var twoRows: [[String: Any]] = []
        let sectionContents = browseSectionContents(json)
        if !sectionContents.isEmpty {
            for section in sectionContents {
                if let grid = section["gridRenderer"] as? [String: Any],
                   let items = grid["items"] as? [[String: Any]] {
                    appendTwoRowItems(from: items, into: &twoRows)
                } else if let shelf = (section["musicCarouselShelfRenderer"] as? [String: Any])
                            ?? (section["musicShelfRenderer"] as? [String: Any]),
                          let contents = shelf["contents"] as? [[String: Any]] {
                    appendTwoRowItems(from: contents, into: &twoRows)
                } else if let itemSection = section["itemSectionRenderer"] as? [String: Any],
                          let contents = itemSection["contents"] as? [[String: Any]] {
                    for sub in contents {
                        if let grid = sub["gridRenderer"] as? [String: Any],
                           let items = grid["items"] as? [[String: Any]] {
                            appendTwoRowItems(from: items, into: &twoRows)
                        }
                    }
                }
            }
        }
        if let gridContinuation = json.dict("continuationContents")?.dict("gridContinuation"),
           let items = gridContinuation["items"] as? [[String: Any]] {
            appendTwoRowItems(from: items, into: &twoRows)
        }
        if twoRows.isEmpty {
            twoRows = findAllDictionaries(forKeys: ["musicTwoRowItemRenderer"], in: json, stopAtMatch: true)
        }

        var results: [PlaylistSummary] = []
        results.reserveCapacity(twoRows.count)
        var seen = Set<String>()
        for item in twoRows {
            if case .playlist(let summary) = parseTwoRowItem(item),
               seen.insert(summary.id).inserted {
                results.append(summary)
            }
        }
        return results
    }

    // MARK: - Playlist Detail

    static func parsePlaylistDetail(id: String, json: [String: Any]) -> PlaylistDetail {
        let (targetedHeader, targetedEditable) = resolvePlaylistHeader(json)
        var header: [String: Any]?
        let isEditable: Bool
        if let targetedHeader {
            header = targetedHeader
            isEditable = targetedEditable
        } else {
            let editable = findFirstDictionary(forKey: "musicEditablePlaylistDetailHeaderRenderer", in: json)
            isEditable = editable != nil
            header = findFirstDictionary(forKey: "musicResponsiveHeaderRenderer", in: json)
                ?? findFirstDictionary(forKey: "musicDetailHeaderRenderer", in: json)
                ?? editable?.dict("header")?.dict("musicResponsiveHeaderRenderer")
        }

        // An artist page has a header of its own kind. Without it the page keeps the name it was opened with.
        let isArtist = id.hasPrefix("UC")
        if isArtist, header == nil {
            header = json.dict("header")?.dict("musicImmersiveHeaderRenderer")
                ?? json.dict("header")?.dict("musicVisualHeaderRenderer")
        }

        let title = extractText(header?["title"]) ?? (isArtist ? "" : "Playlist")
        var subtitle = extractText(header?["subtitle"])
        // An album names its artist apart from the subtitle.
        if id.hasPrefix("MPREb_") || id.hasPrefix("OLAK"), let artist = extractText(header?["straplineTextOne"]) {
            subtitle = [artist, subtitle].compactMap { $0 }.joined(separator: " • ")
        }
        let desc = extractText(header?["description"])
        let artURL = extractThumbnail(header?["thumbnail"])

        let shelf = resolvePlaylistShelf(json)
            ?? findFirstDictionary(forKey: "musicPlaylistShelfRenderer", in: json)
            ?? findFirstDictionary(forKey: "musicShelfRenderer", in: json)
        let contents = shelf?["contents"] as? [[String: Any]] ?? []

        var tracks = parseTrackEntries(contents)
        if id.hasPrefix("MPREb_") || id.hasPrefix("OLAK") {
            // Album rows leave out whatever the header already says.
            let headerArtists = parseAlbumArtists(header)
            let album = AlbumRef(id: id, name: title)
            tracks = tracks.map { fillGaps(in: $0, artists: headerArtists, album: album, artworkURL: artURL) }
        }

        return PlaylistDetail(
            id: id,
            title: title,
            subtitle: subtitle,
            descriptionText: desc,
            artworkURL: artURL,
            tracks: tracks,
            continuation: shelf.flatMap { continuationToken(in: $0, entries: contents) },
            isEditable: isEditable
        )
    }

    /// Reads one follow-up page of a playlist: its tracks and the token for the page after it.
    static func parsePlaylistContinuation(_ json: [String: Any]) -> (tracks: [Track], continuation: String?) {
        let shelf = json.dict("continuationContents")?.dict("musicPlaylistShelfContinuation")
            ?? json.dict("continuationContents")?.dict("musicShelfContinuation")
            ?? [:]
        let entries = (shelf["contents"] as? [[String: Any]]) ?? appendedContinuationItems(json)
        return (parseTrackEntries(entries), continuationToken(in: shelf, entries: entries))
    }

    /// The token for the next page of a playlist grid, from either a first or a follow-up page.
    static func parseGridContinuationToken(_ json: [String: Any]) -> String? {
        let grid = json.dict("continuationContents")?.dict("gridContinuation")
            ?? findFirstDictionary(forKey: "gridRenderer", in: json)
            ?? [:]
        let entries = (grid["items"] as? [[String: Any]]) ?? appendedContinuationItems(json)
        return continuationToken(in: grid, entries: entries)
    }

    private static func appendedContinuationItems(_ json: [String: Any]) -> [[String: Any]] {
        let actions = json["onResponseReceivedActions"] as? [[String: Any]] ?? []
        return actions.flatMap {
            $0.dict("appendContinuationItemsAction")?["continuationItems"] as? [[String: Any]] ?? []
        }
    }

    /// Newer responses end the list with a `continuationItemRenderer`; older ones carry
    /// `continuations` next to it.
    private static func continuationToken(in container: [String: Any], entries: [[String: Any]]) -> String? {
        if let token = entries.last?.dict("continuationItemRenderer")?
            .dict("continuationEndpoint")?
            .dict("continuationCommand")?["token"] as? String {
            return token
        }
        let legacy = (container["continuations"] as? [[String: Any]])?.first
        return legacy?.dict("nextContinuationData")?["continuation"] as? String
    }

    private static func parseTrackEntries(_ entries: [[String: Any]]) -> [Track] {
        entries.compactMap { entry in
            (entry["musicResponsiveListItemRenderer"] as? [String: Any]).flatMap(parseResponsiveTrack)
        }
    }

    private static func fillGaps(
        in track: Track,
        artists: [ArtistRef],
        album: AlbumRef? = nil,
        artworkURL: URL? = nil
    ) -> Track {
        Track(
            id: track.id,
            title: track.title,
            artists: track.artists.isEmpty ? artists : track.artists,
            album: track.album ?? album,
            durationSeconds: track.durationSeconds,
            artworkURL: track.artworkURL ?? artworkURL,
            isExplicit: track.isExplicit,
            setVideoId: track.setVideoId
        )
    }

    private static func parseAlbumArtists(_ header: [String: Any]?) -> [ArtistRef] {
        if let runs = header?.dict("straplineTextOne")?["runs"] as? [[String: Any]] {
            let artists = parseRunsMetadata(runs).0
            if !artists.isEmpty { return artists }
        }
        // Older headers put the linked artist in the subtitle ("Album • Artist • 2007").
        let subtitleRuns = header?.dict("subtitle")?["runs"] as? [[String: Any]] ?? []
        return parseRunsMetadata(subtitleRuns).0.filter { $0.id != nil }
    }

    // MARK: - Search

    static func parseSearchSuggestions(_ json: [String: Any]) -> [String] {
        var renderers: [[String: Any]] = []
        if let sections = json["contents"] as? [[String: Any]] {
            for section in sections {
                if let suggestionSection = section["searchSuggestionsSectionRenderer"] as? [String: Any],
                   let contents = suggestionSection["contents"] as? [[String: Any]] {
                    for entry in contents {
                        if let renderer = entry["searchSuggestionRenderer"] as? [String: Any] {
                            renderers.append(renderer)
                        }
                    }
                }
            }
        }
        if renderers.isEmpty {
            renderers = findAllDictionaries(forKeys: ["searchSuggestionRenderer"], in: json, stopAtMatch: true)
        }
        return renderers.compactMap { extractText($0["suggestion"]) }
    }

    static func parseSearchResults(_ json: [String: Any]) -> SearchResults {
        var tracks: [Track] = []
        var seenTrackIds = Set<String>()
        var albums: [PlaylistSummary] = []
        var playlists: [PlaylistSummary] = []
        var artists: [PlaylistSummary] = []

        var cardShelf: [String: Any]?
        var listItems: [[String: Any]] = []

        let sectionContents = searchSectionContents(json)
        if !sectionContents.isEmpty {
            for section in sectionContents {
                if cardShelf == nil, let card = section["musicCardShelfRenderer"] as? [String: Any] {
                    cardShelf = card
                    if let cardContents = card["contents"] as? [[String: Any]] {
                        appendResponsiveItems(from: cardContents, into: &listItems)
                    }
                } else if let shelf = section["musicShelfRenderer"] as? [String: Any],
                          let contents = shelf["contents"] as? [[String: Any]] {
                    appendResponsiveItems(from: contents, into: &listItems)
                } else if let itemSection = section["itemSectionRenderer"] as? [String: Any],
                          let contents = itemSection["contents"] as? [[String: Any]] {
                    // Current responses put each result straight into its own section.
                    appendResponsiveItems(from: contents, into: &listItems)
                    for sub in contents {
                        if cardShelf == nil, let card = sub["musicCardShelfRenderer"] as? [String: Any] {
                            cardShelf = card
                            if let cardContents = card["contents"] as? [[String: Any]] {
                                appendResponsiveItems(from: cardContents, into: &listItems)
                            }
                        } else if let shelf = sub["musicShelfRenderer"] as? [String: Any],
                                  let subContents = shelf["contents"] as? [[String: Any]] {
                            appendResponsiveItems(from: subContents, into: &listItems)
                        }
                    }
                }
            }
        } else {
            cardShelf = findFirstDictionary(forKey: "musicCardShelfRenderer", in: json)
            listItems = findAllDictionaries(forKeys: ["musicResponsiveListItemRenderer"], in: json, stopAtMatch: true)
        }

        if let card = cardShelf,
           let runs = card.dict("title")?["runs"] as? [[String: Any]],
           let firstRun = runs.first,
           let videoId = firstRun.dict("navigationEndpoint")?.dict("watchEndpoint")?["videoId"] as? String {
            let title = extractText(card["title"]) ?? "Unknown"
            // The subtitle reads like "Song • Artist • 3:45"; split it rather than using it whole.
            let subtitleRuns = card.dict("subtitle")?["runs"] as? [[String: Any]] ?? []
            let (artists, album, duration) = parseRunsMetadata(subtitleRuns)
            let art = extractThumbnail(card["thumbnail"])
            if seenTrackIds.insert(videoId).inserted {
                tracks.append(Track(
                    id: videoId,
                    title: title,
                    artists: artists,
                    album: album,
                    durationSeconds: duration,
                    artworkURL: art,
                    isExplicit: hasExplicitBadge(card["subtitleBadges"])
                ))
            }
        }

        // Songs under an artist's top-result card leave out the artist.
        let cardTitleRuns = cardShelf?.dict("title")?["runs"] as? [[String: Any]] ?? []
        let cardArtists = parseRunsMetadata(cardTitleRuns).0.filter { $0.id != nil }
        let cardTrackIds = Set(parseTrackEntries(cardShelf?["contents"] as? [[String: Any]] ?? []).map(\.id))

        for item in listItems {
            if var track = parseResponsiveTrack(item) {
                if cardTrackIds.contains(track.id) {
                    track = fillGaps(in: track, artists: cardArtists)
                }
                if seenTrackIds.insert(track.id).inserted {
                    tracks.append(track)
                }
                continue
            }
            if let nav = item["navigationEndpoint"] as? [String: Any],
               let browseId = nav.dict("browseEndpoint")?["browseId"] as? String {
                let title = extractFlexColumnText(item, index: 0) ?? "Unknown"
                let subtitle = extractFlexColumnText(item, index: 1)
                let art = extractThumbnail(item["thumbnail"])
                if browseId.hasPrefix("MPREb_") || browseId.hasPrefix("OLAK") {
                    albums.append(PlaylistSummary(id: browseId, title: title, subtitle: subtitle, artworkURL: art, isAlbum: true))
                } else if browseId.hasPrefix("UC") {
                    artists.append(PlaylistSummary(id: browseId, title: title, subtitle: subtitle, artworkURL: art, isAlbum: false))
                } else if browseId.hasPrefix("VL") || browseId.hasPrefix("PL") {
                    playlists.append(PlaylistSummary(id: browseId, title: title, subtitle: subtitle, artworkURL: art, isAlbum: false))
                }
            }
        }

        return SearchResults(tracks: tracks, albums: albums, playlists: playlists, artists: artists)
    }

    // MARK: - Next / Queue / Lyrics

    /// The tab is called "Lyrics" in English only, but its address starts the same in every language.
    private static let lyricsPrefix = "MPLYt"

    static func parseNextQueue(_ json: [String: Any]) -> ([Track], String?) {
        var panelItems: [[String: Any]] = []
        var lyricsBrowseId: String?

        if let tabs = json.dict("contents")?
            .dict("singleColumnMusicWatchNextResultsRenderer")?
            .dict("tabbedRenderer")?
            .dict("watchNextTabbedResultsRenderer")?["tabs"] as? [[String: Any]] {
            for tabEntry in tabs {
                guard let tab = tabEntry["tabRenderer"] as? [String: Any] else { continue }
                if lyricsBrowseId == nil,
                   let browseId = tab.dict("endpoint")?.dict("browseEndpoint")?["browseId"] as? String,
                   browseId.hasPrefix(lyricsPrefix) {
                    lyricsBrowseId = browseId
                }
                if panelItems.isEmpty,
                   let queueContents = tab.dict("content")?
                    .dict("musicQueueRenderer")?
                    .dict("content")?
                    .dict("playlistPanelRenderer")?["contents"] as? [[String: Any]] {
                    appendPanelItems(from: queueContents, into: &panelItems)
                }
            }
        } else if let contContents = json.dict("continuationContents")?
            .dict("playlistPanelContinuation")?["contents"] as? [[String: Any]] {
            appendPanelItems(from: contContents, into: &panelItems)
        }

        if panelItems.isEmpty {
            panelItems = findAllDictionaries(forKeys: ["playlistPanelVideoRenderer"], in: json, stopAtMatch: true)
        }
        if lyricsBrowseId == nil {
            let tabs = findAllDictionaries(forKeys: ["tabRenderer"], in: json, stopAtMatch: false)
            for tab in tabs {
                if let browseId = tab.dict("endpoint")?.dict("browseEndpoint")?["browseId"] as? String,
                   browseId.hasPrefix(lyricsPrefix) {
                    lyricsBrowseId = browseId
                    break
                }
            }
        }

        var tracks: [Track] = []
        tracks.reserveCapacity(panelItems.count)
        for item in panelItems {
            guard let videoId = item["videoId"] as? String else { continue }
            let title = extractText(item["title"]) ?? "Unknown"
            let bylineRuns = (item.dict("longBylineText")?["runs"] as? [[String: Any]])
                ?? (item.dict("shortBylineText")?["runs"] as? [[String: Any]])
                ?? []
            let (artists, album, duration) = parseRunsMetadata(bylineRuns)
            let durationSec = duration ?? parseDurationString(extractText(item["lengthText"]))
            let art = extractThumbnail(item["thumbnail"])
            tracks.append(Track(
                id: videoId,
                title: title,
                artists: artists,
                album: album,
                durationSeconds: durationSec,
                artworkURL: art,
                isExplicit: hasExplicitBadge(item["badges"])
            ))
        }

        return (tracks, lyricsBrowseId)
    }

    static func parseLyricsText(_ json: [String: Any]) -> String? {
        for section in browseSectionContents(json) {
            if let renderer = section["musicDescriptionShelfRenderer"] as? [String: Any] {
                return extractText(renderer["description"])
            }
        }
        if let renderer = findFirstDictionary(forKey: "musicDescriptionShelfRenderer", in: json) {
            return extractText(renderer["description"])
        }
        return nil
    }

    // MARK: - Targeted Path Helpers

    private static func browseSectionContents(_ json: [String: Any]) -> [[String: Any]] {
        if let contents = json["contents"] as? [String: Any] {
            if let tabs = contents.dict("singleColumnBrowseResultsRenderer")?["tabs"] as? [[String: Any]] {
                for tabEntry in tabs {
                    if let list = tabEntry.dict("tabRenderer")?
                        .dict("content")?
                        .dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
                        return list
                    }
                }
            }
            if let list = contents.dict("twoColumnBrowseResultsRenderer")?
                .dict("secondaryContents")?
                .dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
                return list
            }
            if let list = contents.dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
                return list
            }
        }
        if let list = json.dict("continuationContents")?
            .dict("sectionListContinuation")?["contents"] as? [[String: Any]] {
            return list
        }
        return []
    }

    private static func searchSectionContents(_ json: [String: Any]) -> [[String: Any]] {
        if let contents = json["contents"] as? [String: Any] {
            if let tabs = contents.dict("tabbedSearchResultsRenderer")?["tabs"] as? [[String: Any]] {
                // Prefer the selected tab if present, else first tab with content
                for tabEntry in tabs {
                    if let tab = tabEntry["tabRenderer"] as? [String: Any],
                       (tab["selected"] as? Bool) == true,
                       let list = tab.dict("content")?.dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
                        return list
                    }
                }
                for tabEntry in tabs {
                    if let list = tabEntry.dict("tabRenderer")?
                        .dict("content")?
                        .dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
                        return list
                    }
                }
            }
            if let list = contents.dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
                return list
            }
        }
        if let musicShelf = json.dict("continuationContents")?.dict("musicShelfContinuation") {
            return [["musicShelfRenderer": musicShelf]]
        }
        if let list = json.dict("continuationContents")?
            .dict("sectionListContinuation")?["contents"] as? [[String: Any]] {
            return list
        }
        return []
    }

    private static func resolvePlaylistHeader(_ json: [String: Any]) -> ([String: Any]?, Bool) {
        if let tabs = json.dict("contents")?
            .dict("twoColumnBrowseResultsRenderer")?["tabs"] as? [[String: Any]],
           let firstTab = tabs.first,
           let sections = firstTab.dict("tabRenderer")?
            .dict("content")?
            .dict("sectionListRenderer")?["contents"] as? [[String: Any]] {
            for section in sections {
                if let responsive = section["musicResponsiveHeaderRenderer"] as? [String: Any] {
                    return (responsive, false)
                }
                if let detail = section["musicDetailHeaderRenderer"] as? [String: Any] {
                    return (detail, false)
                }
                if let editable = section["musicEditablePlaylistDetailHeaderRenderer"] as? [String: Any] {
                    let inner = editable.dict("header")?.dict("musicResponsiveHeaderRenderer")
                        ?? editable.dict("header")?.dict("musicDetailHeaderRenderer")
                    return (inner, true)
                }
            }
        }
        if let rootHeader = json["header"] as? [String: Any] {
            if let responsive = rootHeader["musicResponsiveHeaderRenderer"] as? [String: Any] {
                return (responsive, false)
            }
            if let detail = rootHeader["musicDetailHeaderRenderer"] as? [String: Any] {
                return (detail, false)
            }
            if let editable = rootHeader["musicEditablePlaylistDetailHeaderRenderer"] as? [String: Any] {
                let inner = editable.dict("header")?.dict("musicResponsiveHeaderRenderer")
                    ?? editable.dict("header")?.dict("musicDetailHeaderRenderer")
                return (inner, true)
            }
        }
        return (nil, false)
    }

    private static func resolvePlaylistShelf(_ json: [String: Any]) -> [String: Any]? {
        if let cont = json.dict("continuationContents")?.dict("musicPlaylistShelfContinuation") {
            return cont
        }
        for section in browseSectionContents(json) {
            if let shelf = section["musicPlaylistShelfRenderer"] as? [String: Any] {
                return shelf
            }
            if let shelf = section["musicShelfRenderer"] as? [String: Any] {
                return shelf
            }
        }
        return nil
    }

    private static func collectShelves(from sections: [[String: Any]], into out: inout [[String: Any]]) {
        for section in sections {
            if let carousel = section["musicCarouselShelfRenderer"] as? [String: Any] {
                out.append(carousel)
            } else if let shelf = section["musicShelfRenderer"] as? [String: Any] {
                out.append(shelf)
            } else if let itemSection = section["itemSectionRenderer"] as? [String: Any],
                      let contents = itemSection["contents"] as? [[String: Any]] {
                collectShelves(from: contents, into: &out)
            }
        }
    }

    private static func appendTwoRowItems(from entries: [[String: Any]], into out: inout [[String: Any]]) {
        for entry in entries {
            if let item = entry["musicTwoRowItemRenderer"] as? [String: Any] {
                out.append(item)
            }
        }
    }

    private static func appendResponsiveItems(from entries: [[String: Any]], into out: inout [[String: Any]]) {
        for entry in entries {
            if let item = entry["musicResponsiveListItemRenderer"] as? [String: Any] {
                out.append(item)
            }
        }
    }

    private static func appendPanelItems(from entries: [[String: Any]], into out: inout [[String: Any]]) {
        for entry in entries {
            if let item = entry["playlistPanelVideoRenderer"] as? [String: Any] {
                out.append(item)
            } else if let wrapper = entry["playlistPanelVideoWrapperRenderer"] as? [String: Any],
                      let primary = wrapper.dict("primaryRenderer")?.dict("playlistPanelVideoRenderer") {
                out.append(primary)
            }
        }
    }

    // MARK: - Item Parsers

    private static func parseTwoRowItem(_ item: [String: Any]) -> HomeItem? {
        let title = extractText(item["title"]) ?? ""
        guard !title.isEmpty else { return nil }
        let subtitle = extractText(item["subtitle"])
        let art = extractThumbnail(item["thumbnailRenderer"]) ?? extractThumbnail(item["thumbnail"])

        let nav = item["navigationEndpoint"] as? [String: Any]
        if let videoId = nav?.dict("watchEndpoint")?["videoId"] as? String {
            let runs = item.dict("subtitle")?["runs"] as? [[String: Any]] ?? []
            let (artists, album, _) = parseRunsMetadata(runs)
            let finalArtists = artists.isEmpty ? [ArtistRef(name: subtitle ?? String(localized: "Unknown Artist"))] : artists
            return .track(Track(
                id: videoId,
                title: title,
                artists: finalArtists,
                album: album,
                artworkURL: art,
                isExplicit: hasExplicitBadge(item["subtitleBadges"])
            ))
        }

        if let browseId = nav?.dict("browseEndpoint")?["browseId"] as? String {
            let isAlbum = browseId.hasPrefix("MPREb_") || browseId.hasPrefix("OLAK")
            return .playlist(PlaylistSummary(id: browseId, title: title, subtitle: subtitle, artworkURL: art, isAlbum: isAlbum))
        }
        return nil
    }

    private static func parseResponsiveTrack(_ item: [String: Any]) -> Track? {
        let playlistItemData = item["playlistItemData"] as? [String: Any]
        let flexColumns = item["flexColumns"] as? [[String: Any]]
        let flex0Text = flexColumns?.first?.dict("musicResponsiveListItemFlexColumnRenderer")?.dict("text")
        let flex0FirstRun = (flex0Text?["runs"] as? [[String: Any]])?.first

        let videoId = (playlistItemData?["videoId"] as? String)
            ?? (item.dict("overlay")?
                .dict("musicItemThumbnailOverlayRenderer")?
                .dict("content")?
                .dict("musicPlayButtonRenderer")?
                .dict("playNavigationEndpoint")?
                .dict("watchEndpoint")?["videoId"] as? String)
            ?? (flex0FirstRun?.dict("navigationEndpoint")?.dict("watchEndpoint")?["videoId"] as? String)
        guard let videoId, !videoId.isEmpty else { return nil }

        let title = extractText(flex0Text) ?? "Unknown"
        let flex1Runs: [[String: Any]]
        if let flexColumns, flexColumns.count > 1 {
            flex1Runs = flexColumns[1]
                .dict("musicResponsiveListItemFlexColumnRenderer")?
                .dict("text")?["runs"] as? [[String: Any]] ?? []
        } else {
            flex1Runs = []
        }
        let (artists, inlineAlbum, durationFromFlex) = parseRunsMetadata(flex1Runs)
        // Playlist rows keep the album in a column of its own.
        let album = inlineAlbum ?? flexColumns?.dropFirst(2).lazy.compactMap { column in
            let runs = column.dict("musicResponsiveListItemFlexColumnRenderer")?
                .dict("text")?["runs"] as? [[String: Any]]
            return runs.flatMap { parseRunsMetadata($0).1 }
        }.first

        let fixedDurationText = extractText(
            (item["fixedColumns"] as? [[String: Any]])?.first?
                .dict("musicResponsiveListItemFixedColumnRenderer")?["text"]
        )
        let duration = durationFromFlex ?? parseDurationString(fixedDurationText)
        let art = extractThumbnail(item["thumbnail"])
        let setVideoId = playlistItemData?["playlistSetVideoId"] as? String

        return Track(
            id: videoId,
            title: title,
            artists: artists,
            album: album,
            durationSeconds: duration,
            artworkURL: art,
            isExplicit: hasExplicitBadge(item["badges"]),
            setVideoId: setVideoId
        )
    }

    private static func hasExplicitBadge(_ badges: Any?) -> Bool {
        (badges as? [[String: Any]] ?? []).contains { badge in
            badge.dict("musicInlineBadgeRenderer")?.dict("icon")?["iconType"] as? String == "MUSIC_EXPLICIT_BADGE"
        }
    }

    /// What YouTube Music puts before the artist to say what an item is, in the app's languages.
    private static let typeLabels: Set<String> = [
        "Song", "Video", "Album", "Single", "EP", "Playlist",
        "เพลง", "วิดีโอ", "อัลบั้ม", "ซิงเกิล", "เพลย์ลิสต์",
        "曲", "動画", "アルバム", "シングル", "プレイリスト",
        "노래", "동영상", "앨범", "싱글", "재생목록",
        "歌曲", "视频", "专辑", "单曲", "播放列表", "影片", "專輯", "單曲", "播放清單",
        "Bài hát", "Đĩa nhạc", "Đĩa đơn", "Danh sách phát",
        "Lagu", "Rekod single", "Senarai Main",
        "गाना", "वीडियो", "एल्\u{200D}बम", "सिंगल", "प्लेलिस्ट",
        "أغنية", "فيديو", "ألبوم", "أغنية منفردة", "قائمة تشغيل",
        "Şarkı", "Albüm", "Oynatma listesi",
        "Композиция", "Видео", "Альбом", "Сингл", "Плейлист",
        "Пісня", "Відео", "Список відтворення",
        "Utwór", "Film", "Singiel", "Playlista",
        "Titel", "Titre", "Vidéo",
        "Canción", "Vídeo", "Álbum", "Lista de reproducción", "Música",
        "Brano", "Singolo", "Nummer",
        "Låt", "Singel", "Spellista",
        "Skladba", "Singl"
    ]

    private static func parseRunsMetadata(_ runs: [[String: Any]]) -> ([ArtistRef], AlbumRef?, TimeInterval?) {
        var artists: [ArtistRef] = []
        var album: AlbumRef?
        var duration: TimeInterval?

        for (index, run) in runs.enumerated() {
            guard let text = run["text"] as? String else { continue }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // Only the first word can say what the item is; later on it could be a real name.
            if index == 0, run["navigationEndpoint"] == nil, typeLabels.contains(trimmed) { continue }
            if trimmed.isEmpty || trimmed == "•" || trimmed == "," || trimmed == "&" { continue }

            if let browseId = run.dict("navigationEndpoint")?.dict("browseEndpoint")?["browseId"] as? String {
                if browseId.hasPrefix("MPREb_") || browseId.hasPrefix("OLAK") {
                    album = AlbumRef(id: browseId, name: trimmed)
                } else if browseId.hasPrefix("UC") {
                    artists.append(ArtistRef(id: browseId, name: trimmed))
                }
            } else if let dur = parseDurationString(trimmed) {
                duration = dur
            } else if !trimmed.hasSuffix("plays"),
                      !trimmed.hasSuffix("views"),
                      artists.isEmpty {
                artists.append(ArtistRef(name: trimmed))
            }
        }
        return (artists, album, duration)
    }

    // MARK: - Helpers

    private static func extractFlexColumnText(_ item: [String: Any], index: Int) -> String? {
        guard let cols = item["flexColumns"] as? [[String: Any]], index >= 0, index < cols.count else {
            return nil
        }
        return extractText(cols[index].dict("musicResponsiveListItemFlexColumnRenderer")?["text"])
    }

    private static func extractText(_ obj: Any?) -> String? {
        guard let dict = obj as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String { return simple }
        if let runs = dict["runs"] as? [[String: Any]] {
            if runs.count == 1 {
                let text = runs[0]["text"] as? String
                return (text?.isEmpty == false) ? text : nil
            }
            var joined = ""
            for run in runs {
                if let text = run["text"] as? String {
                    joined.append(text)
                }
            }
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    private static func extractThumbnail(_ obj: Any?) -> URL? {
        guard let dict = obj as? [String: Any] else { return nil }
        let thumbnails = (dict.dict("musicThumbnailRenderer")?.dict("thumbnail")?["thumbnails"] as? [[String: Any]])
            ?? (dict["thumbnails"] as? [[String: Any]])
        guard let thumbnails, !thumbnails.isEmpty else { return nil }
        let best = thumbnails.max { lhs, rhs in
            (lhs["width"] as? Int ?? 0) < (rhs["width"] as? Int ?? 0)
        } ?? thumbnails.last
        guard var urlStr = best?["url"] as? String, !urlStr.isEmpty else { return nil }
        if urlStr.hasPrefix("//") {
            urlStr = "https:" + urlStr
        }
        return URL(string: urlStr)
    }

    static func parseDurationString(_ raw: String?) -> TimeInterval? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let rawParts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard rawParts.count == 2 || rawParts.count == 3 else { return nil }
        var parts: [Double] = []
        parts.reserveCapacity(rawParts.count)
        for (idx, seg) in rawParts.enumerated() {
            guard !seg.isEmpty,
                  let val = Double(seg),
                  val.isFinite,
                  val >= 0 else { return nil }
            if idx > 0 && val >= 60 { return nil }
            parts.append(val)
        }
        if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        }
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }

    // MARK: - Bounded Fallback Scanners

    private static func findFirstDictionary(forKey key: String, in node: Any) -> [String: Any]? {
        if let dict = node as? [String: Any] {
            if let match = dict[key] as? [String: Any] { return match }
            for (k, value) in dict {
                if ignoredSearchKeys.contains(k) { continue }
                if let found = findFirstDictionary(forKey: key, in: value) { return found }
            }
        } else if let array = node as? [Any] {
            for item in array {
                if let found = findFirstDictionary(forKey: key, in: item) { return found }
            }
        }
        return nil
    }

    private static func findAllDictionaries(
        forKeys keys: Set<String>,
        in node: Any,
        stopAtMatch: Bool
    ) -> [[String: Any]] {
        var results: [[String: Any]] = []
        collectDictionaries(forKeys: keys, in: node, stopAtMatch: stopAtMatch, into: &results)
        return results
    }

    private static func collectDictionaries(
        forKeys keys: Set<String>,
        in node: Any,
        stopAtMatch: Bool,
        into results: inout [[String: Any]]
    ) {
        if let dict = node as? [String: Any] {
            for (k, value) in dict {
                if keys.contains(k), let match = value as? [String: Any] {
                    results.append(match)
                    if stopAtMatch { continue }
                }
                if ignoredSearchKeys.contains(k) { continue }
                collectDictionaries(forKeys: keys, in: value, stopAtMatch: stopAtMatch, into: &results)
            }
        } else if let array = node as? [Any] {
            for item in array {
                collectDictionaries(forKeys: keys, in: item, stopAtMatch: stopAtMatch, into: &results)
            }
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    @inline(__always)
    func dict(_ key: String) -> [String: Any]? {
        self[key] as? [String: Any]
    }
}
