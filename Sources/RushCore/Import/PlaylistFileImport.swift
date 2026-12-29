import Foundation

public enum PlaylistFileFormat: String, Sendable, CaseIterable {
    case csv
    case m3u
    case pls
    case xspf
    case appleMusicXML

    public var displayName: String {
        switch self {
        case .csv: return "CSV"
        case .m3u: return "M3U"
        case .pls: return "PLS"
        case .xspf: return "XSPF"
        case .appleMusicXML: return "Apple Music XML"
        }
    }

    public static func detect(fileExtension: String, text: String) -> PlaylistFileFormat? {
        switch fileExtension.lowercased() {
        case "csv":
            return .csv
        case "m3u", "m3u8":
            return .m3u
        case "pls":
            return .pls
        case "xspf":
            return .xspf
        case "xml":
            if isAppleMusicXML(text) {
                return .appleMusicXML
            }
            if text.localizedCaseInsensitiveContains("<playlist") {
                return .xspf
            }
            return nil
        default:
            return detect(from: text)
        }
    }

    public static func detect(from text: String) -> PlaylistFileFormat? {
        let trimmed = PlaylistFileParser.strippingBOM(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let upperPrefix = trimmed.prefix(128).uppercased()
        if upperPrefix.hasPrefix("#EXTM3U") || upperPrefix.contains("#EXTINF:") {
            return .m3u
        }
        if upperPrefix.hasPrefix("[PLAYLIST]") {
            return .pls
        }
        if upperPrefix.hasPrefix("<?XML") || upperPrefix.hasPrefix("<PLIST") || upperPrefix.hasPrefix("<PLAYLIST") {
            if isAppleMusicXML(trimmed) {
                return .appleMusicXML
            }
            if upperPrefix.hasPrefix("<?XML") || upperPrefix.hasPrefix("<PLAYLIST") {
                return .xspf
            }
        }
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map { String($0).lowercased() } ?? ""
        if firstLine.contains(","),
           firstLine.contains("track name") || firstLine.contains("artist name") || firstLine.contains("title") {
            return .csv
        }
        return nil
    }

    private static func isAppleMusicXML(_ text: String) -> Bool {
        text.localizedCaseInsensitiveContains("<plist") &&
            text.localizedCaseInsensitiveContains("<key>Tracks</key>")
    }
}

public enum PlaylistFileImportError: Error, Equatable, LocalizedError {
    case unsupportedFormat(String)
    case unreadableEncoding
    case noSongs
    case malformedXML
    case fileTooLarge(Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            if ext.isEmpty {
                return String(localized: "Could not recognize this playlist file format.")
            }
            return String(localized: "Unsupported playlist file format (.\(ext)).")
        case .unreadableEncoding:
            return String(localized: "The playlist file could not be decoded as text.")
        case .noSongs:
            return String(localized: "No songs were found in that playlist file.")
        case .malformedXML:
            return String(localized: "The XML playlist file is malformed and could not be read.")
        case .fileTooLarge(let bytes):
            return String(localized: "The playlist file is too large (\(bytes) bytes).")
        }
    }
}

public struct ParsedPlaylistFile: Sendable, Hashable {
    public let format: PlaylistFileFormat
    public let album: ImportedAlbum

    public init(format: PlaylistFileFormat, album: ImportedAlbum) {
        self.format = format
        self.album = album
    }
}

/// Pure-Swift parser for Exportify CSV, M3U/M3U8, PLS, and XSPF playlist files.
public enum PlaylistFileParser {
    public static let maxFileBytes = 5 * 1024 * 1024 // 5 MB

    public static func parse(url: URL) throws -> ParsedPlaylistFile {
        if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > maxFileBytes {
            throw PlaylistFileImportError.fileTooLarge(size)
        }
        let data = try Data(contentsOf: url)
        guard data.count <= maxFileBytes else {
            throw PlaylistFileImportError.fileTooLarge(data.count)
        }
        guard let text = decodeText(from: data) else {
            throw PlaylistFileImportError.unreadableEncoding
        }
        let ext = url.pathExtension
        guard let format = PlaylistFileFormat.detect(fileExtension: ext, text: text) else {
            throw PlaylistFileImportError.unsupportedFormat(ext)
        }
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        let title = fallbackTitle.isEmpty ? "Imported Playlist" : fallbackTitle
        let album = try parse(text: text, format: format, title: title)
        return ParsedPlaylistFile(format: format, album: album)
    }

    public static func parse(
        text: String,
        format: PlaylistFileFormat? = nil,
        title: String = "Imported Playlist"
    ) throws -> ImportedAlbum {
        let clean = strippingBOM(text)
        guard let resolved = format ?? PlaylistFileFormat.detect(from: clean) else {
            throw PlaylistFileImportError.unsupportedFormat("")
        }
        switch resolved {
        case .csv:
            return try parseCSV(clean, title: title)
        case .m3u:
            return try parseM3U(clean, title: title)
        case .pls:
            return try parsePLS(clean, title: title)
        case .xspf:
            return try parseXSPF(clean, title: title)
        case .appleMusicXML:
            return try parseAppleMusicXML(clean, title: title)
        }
    }

    // MARK: - Exportify / RFC 4180 CSV

    public static func parseCSV(_ text: String, title: String = "Imported Playlist") throws -> ImportedAlbum {
        let rows = parseRFC4180Rows(strippingBOM(text))
        guard let headerRow = rows.first else {
            throw PlaylistFileImportError.noSongs
        }
        let headers = headerRow.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

        func column(_ names: [String]) -> Int? {
            for name in names {
                if let idx = headers.firstIndex(of: name) {
                    return idx
                }
            }
            return nil
        }

        guard let titleIdx = column(["track name", "title", "track", "name", "song"]) else {
            throw PlaylistFileImportError.noSongs
        }
        let artistIdx = column(["artist name(s)", "artist name", "artists", "artist"])
        let albumIdx = column(["album name", "album"])
        let durationMsIdx = column(["duration (ms)", "track duration (ms)", "duration_ms"])
        let durationSecIdx = column(["duration (s)", "duration_s", "duration", "length"])
        let explicitIdx = column(["explicit", "is explicit"])
        let isrcIdx = column(["isrc"])

        func cell(_ row: [String], at index: Int?) -> String {
            guard let index, index < row.count else { return "" }
            return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var tracks: [ImportedTrack] = []
        for row in rows.dropFirst() {
            let trackTitle = cell(row, at: titleIdx)
            guard !trackTitle.isEmpty else { continue }

            // Exportify separates multiple artists with semicolons (e.g. "A;B" or "A; B").
            let rawArtist = cell(row, at: artistIdx)
            let artist = rawArtist
                .components(separatedBy: ";")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")

            let albumName = cell(row, at: albumIdx)

            let duration: TimeInterval?
            if let msRaw = Double(cell(row, at: durationMsIdx)), msRaw > 0 {
                duration = msRaw / 1000.0
            } else if let secRaw = Double(cell(row, at: durationSecIdx)), secRaw > 0 {
                duration = secRaw
            } else {
                duration = nil
            }

            let explicitText = cell(row, at: explicitIdx).lowercased()
            let isExplicit = explicitText == "true" || explicitText == "1" || explicitText == "yes"

            let isrcText = cell(row, at: isrcIdx)
            let isrc = isrcText.isEmpty ? nil : isrcText

            tracks.append(ImportedTrack(
                title: trackTitle,
                artist: artist,
                album: albumName,
                durationSeconds: duration,
                isExplicit: isExplicit,
                isrc: isrc
            ))
        }

        guard !tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: title, artist: "CSV Import", tracks: tracks)
    }

    /// Pure RFC 4180 tokenizer supporting quoted fields, escaped quotes (`""`), and embedded newlines.
    /// Iterates `unicodeScalars` so `\r\n` is never collapsed into a single Swift `Character` grapheme cluster.
    static func parseRFC4180Rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var inQuotes = false
        let scalars = text.unicodeScalars
        var index = scalars.startIndex

        while index < scalars.endIndex {
            let scalar = scalars[index]
            if inQuotes {
                if scalar == "\"" {
                    let next = scalars.index(after: index)
                    if next < scalars.endIndex && scalars[next] == "\"" {
                        field.append("\"")
                        index = scalars.index(after: next)
                    } else {
                        inQuotes = false
                        index = next
                    }
                } else {
                    field.append(scalar)
                    index = scalars.index(after: index)
                }
            } else {
                switch scalar {
                case "\"":
                    if field.isEmpty {
                        inQuotes = true
                    } else {
                        field.append(scalar)
                    }
                    index = scalars.index(after: index)
                case ",":
                    row.append(String(field))
                    field.removeAll(keepingCapacity: true)
                    index = scalars.index(after: index)
                case "\r", "\n":
                    row.append(String(field))
                    field.removeAll(keepingCapacity: true)
                    if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        rows.append(row)
                    }
                    row = []
                    let next = scalars.index(after: index)
                    if scalar == "\r" && next < scalars.endIndex && scalars[next] == "\n" {
                        index = scalars.index(after: next)
                    } else {
                        index = next
                    }
                default:
                    field.append(scalar)
                    index = scalars.index(after: index)
                }
            }
        }

        row.append(String(field))
        if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            rows.append(row)
        }
        return rows
    }

    // MARK: - M3U / M3U8

    public static func parseM3U(_ text: String, title: String = "Imported Playlist") throws -> ImportedAlbum {
        var playlistTitle = title
        var pendingInfo: (artist: String, title: String, duration: TimeInterval?)?
        var tracks: [ImportedTrack] = []

        for rawLine in strippingBOM(text).split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("#") {
                if let range = line.range(of: "#PLAYLIST:", options: [.anchored, .caseInsensitive]) {
                    let named = line[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                    if !named.isEmpty { playlistTitle = named }
                } else if let range = line.range(of: "#EXTINF:", options: [.anchored, .caseInsensitive]) {
                    let payload = String(line[range.upperBound...])
                    pendingInfo = parseExtInf(payload)
                }
                continue
            }

            if let info = pendingInfo {
                tracks.append(ImportedTrack(
                    title: info.title,
                    artist: info.artist,
                    album: "",
                    durationSeconds: info.duration,
                    isExplicit: false
                ))
                pendingInfo = nil
            } else {
                let fallback = displayFromLocation(line)
                if !fallback.title.isEmpty {
                    tracks.append(ImportedTrack(
                        title: fallback.title,
                        artist: fallback.artist,
                        album: "",
                        durationSeconds: nil,
                        isExplicit: false
                    ))
                }
            }
        }

        // Keep trailing #EXTINF metadata even if no URI line followed.
        if let info = pendingInfo, !info.title.isEmpty {
            tracks.append(ImportedTrack(
                title: info.title,
                artist: info.artist,
                album: "",
                durationSeconds: info.duration,
                isExplicit: false
            ))
        }

        guard !tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: playlistTitle, artist: "M3U Import", tracks: tracks)
    }

    private static func parseExtInf(_ payload: String) -> (artist: String, title: String, duration: TimeInterval?) {
        let parts = payload.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
        let rawDuration = parts.first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        // `#EXTINF:180 tvg-id="...",Artist - Title` can include attributes after the seconds.
        let durationToken = rawDuration.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        let parsedDuration = Double(durationToken).flatMap { $0 > 0 ? $0 : nil }
        let display = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let split = splitArtistTitle(display)
        return (split.artist, split.title, parsedDuration)
    }

    // MARK: - PLS

    public static func parsePLS(_ text: String, title: String = "Imported Playlist") throws -> ImportedAlbum {
        struct Entry {
            var file: String?
            var title: String?
            var length: TimeInterval?
        }

        var entries: [Int: Entry] = [:]
        for rawLine in strippingBOM(text).split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("["), !line.hasPrefix(";"), !line.hasPrefix("#") else { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespacesAndNewlines)

            if key.hasPrefix("file"), let idx = Int(key.dropFirst(4)) {
                entries[idx, default: Entry()].file = value
            } else if key.hasPrefix("title"), let idx = Int(key.dropFirst(5)) {
                entries[idx, default: Entry()].title = value
            } else if key.hasPrefix("length"), let idx = Int(key.dropFirst(6)) {
                entries[idx, default: Entry()].length = Double(value).flatMap { $0 > 0 ? $0 : nil }
            }
        }

        var tracks: [ImportedTrack] = []
        for idx in entries.keys.sorted() {
            guard let entry = entries[idx] else { continue }
            let display: (artist: String, title: String)
            if let entryTitle = entry.title, !entryTitle.isEmpty {
                display = splitArtistTitle(entryTitle)
            } else if let file = entry.file, !file.isEmpty {
                display = displayFromLocation(file)
            } else {
                continue
            }
            guard !display.title.isEmpty else { continue }
            tracks.append(ImportedTrack(
                title: display.title,
                artist: display.artist,
                album: "",
                durationSeconds: entry.length,
                isExplicit: false
            ))
        }

        guard !tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: title, artist: "PLS Import", tracks: tracks)
    }

    // MARK: - XSPF

    public static func parseXSPF(_ text: String, title: String = "Imported Playlist") throws -> ImportedAlbum {
        let stripped = strippingBOM(text)
        let upper = stripped.uppercased()
        if upper.contains("<!DOCTYPE") || upper.contains("<!ENTITY") {
            throw PlaylistFileImportError.malformedXML
        }
        let data = Data(stripped.utf8)
        let delegate = XSPFParserDelegate(defaultTitle: title)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else {
            throw PlaylistFileImportError.malformedXML
        }
        guard !delegate.tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: delegate.playlistTitle, artist: "XSPF Import", tracks: delegate.tracks)
    }

    private final class XSPFParserDelegate: NSObject, XMLParserDelegate {
        var playlistTitle: String
        var tracks: [ImportedTrack] = []

        private var elementStack: [String] = []
        private var currentText = ""
        private var insideTrack = false
        private var trackTitle = ""
        private var trackCreator = ""
        private var trackAlbum = ""
        private var trackDurationMs: Double?

        init(defaultTitle: String) {
            self.playlistTitle = defaultTitle
        }

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let name = elementName.lowercased()
            elementStack.append(name)
            currentText = ""
            if name == "track" && elementStack.dropLast().last == "tracklist" {
                insideTrack = true
                trackTitle = ""
                trackCreator = ""
                trackAlbum = ""
                trackDurationMs = nil
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            currentText.append(string)
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            let name = elementName.lowercased()
            let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            let parent = elementStack.dropLast().last

            if !insideTrack && name == "title" && parent == "playlist" && !trimmed.isEmpty {
                playlistTitle = trimmed
            } else if insideTrack && parent == "track" {
                switch name {
                case "title": trackTitle = trimmed
                case "creator": trackCreator = trimmed
                case "album": trackAlbum = trimmed
                case "duration": trackDurationMs = Double(trimmed).flatMap { $0 > 0 ? $0 : nil }
                default: break
                }
            } else if insideTrack && name == "track" && parent == "tracklist" {
                insideTrack = false
                if !trackTitle.isEmpty {
                    tracks.append(ImportedTrack(
                        title: trackTitle,
                        artist: trackCreator,
                        album: trackAlbum,
                        durationSeconds: trackDurationMs.map { $0 / 1000.0 },
                        isExplicit: false
                    ))
                }
            }

            if !elementStack.isEmpty {
                elementStack.removeLast()
            }
            currentText = ""
        }
    }

    // MARK: - Apple Music Library XML

    private static let safePlistDoctypePattern =
        #"<!DOCTYPE\s+plist\s+PUBLIC\s+"-//Apple(?: Computer)?//DTD PLIST 1\.0//EN"\s+"https?://www\.apple\.com/DTDs/PropertyList-1\.0\.dtd"\s*>"#

    public static func parseAppleMusicXML(_ text: String, title: String = "Apple Music Library") throws -> ImportedAlbum {
        let stripped = strippingBOM(text)
        let data = Data(stripped.utf8)
        guard data.count <= maxFileBytes else {
            throw PlaylistFileImportError.fileTooLarge(data.count)
        }

        // Always block entity expansion and internal DTD subsets (Billion Laughs) without copying the full buffer.
        if stripped.range(of: "<!ENTITY", options: .caseInsensitive) != nil {
            throw PlaylistFileImportError.malformedXML
        }

        var sanitizedXML = stripped
        if let doctypeRange = sanitizedXML.range(of: "<!DOCTYPE", options: .caseInsensitive) {
            guard let closeIndex = sanitizedXML[doctypeRange.lowerBound...].firstIndex(of: ">") else {
                throw PlaylistFileImportError.malformedXML
            }
            let declaration = String(sanitizedXML[doctypeRange.lowerBound...closeIndex])
            guard !declaration.contains("["),
                  declaration.range(of: safePlistDoctypePattern, options: [.regularExpression, .caseInsensitive]) != nil
            else {
                throw PlaylistFileImportError.malformedXML
            }
            // Remove the validated safe plist DTD so no parser ever touches a DTD declaration.
            sanitizedXML.removeSubrange(doctypeRange.lowerBound...closeIndex)
            // Reject any second DOCTYPE declaration.
            if sanitizedXML.range(of: "<!DOCTYPE", options: .caseInsensitive) != nil {
                throw PlaylistFileImportError.malformedXML
            }
        }

        let sanitizedData = Data(sanitizedXML.utf8)
        let rawPlist: Any
        do {
            rawPlist = try PropertyListSerialization.propertyList(
                from: sanitizedData,
                options: [],
                format: nil
            )
        } catch {
            throw PlaylistFileImportError.malformedXML
        }

        guard let root = rawPlist as? [String: Any],
              let tracksDict = root["Tracks"] as? [String: Any]
        else {
            throw PlaylistFileImportError.malformedXML
        }

        let sortedKeys = tracksDict.keys.sorted { lhs, rhs in
            switch (Int(lhs), Int(rhs)) {
            case let (l?, r?): return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            default: return lhs < rhs
            }
        }

        var tracks: [ImportedTrack] = []
        tracks.reserveCapacity(tracksDict.count)
        for key in sortedKeys {
            guard let entry = tracksDict[key] as? [String: Any] else { continue }
            let trackTitle = (entry["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !trackTitle.isEmpty else { continue }
            let artist = (entry["Artist"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let album = (entry["Album"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let durationSeconds: TimeInterval?
            if let totalMs = entry["Total Time"] as? NSNumber, totalMs.doubleValue > 0 {
                durationSeconds = totalMs.doubleValue / 1000.0
            } else {
                durationSeconds = nil
            }

            let isExplicit = (entry["Explicit"] as? Bool) ?? false

            tracks.append(ImportedTrack(
                title: trackTitle,
                artist: artist,
                album: album,
                durationSeconds: durationSeconds,
                isExplicit: isExplicit
            ))
        }

        guard !tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: title, artist: "Apple Music XML", tracks: tracks)
    }

    // MARK: - Helpers

    static func strippingBOM(_ text: String) -> String {
        text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    private static func decodeText(from data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }
        return String(data: data, encoding: .windowsCP1252)
    }

    private static func splitArtistTitle(_ display: String) -> (artist: String, title: String) {
        let trimmed = display.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in [" - ", " — ", " – "] {
            if let range = trimmed.range(of: separator) {
                let artist = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                let title = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !artist.isEmpty && !title.isEmpty {
                    return (artist, title)
                }
            }
        }
        return ("", trimmed)
    }

    private static func displayFromLocation(_ location: String) -> (artist: String, title: String) {
        let decoded: String
        if let url = URL(string: location), url.scheme != nil {
            let last = url.deletingPathExtension().lastPathComponent
            decoded = last.removingPercentEncoding ?? last
        } else {
            let normalized = location.replacingOccurrences(of: "\\", with: "/")
            let last = (normalized as NSString).lastPathComponent
            decoded = ((last as NSString).deletingPathExtension).removingPercentEncoding
                ?? (last as NSString).deletingPathExtension
        }
        return splitArtistTitle(decoded)
    }
}
