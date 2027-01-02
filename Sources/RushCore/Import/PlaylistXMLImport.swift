import Foundation

enum PlaylistXMLImport {
    // MARK: - XSPF

    static func parseXSPF(_ text: String, title: String = "Imported Playlist") throws -> ImportedAlbum {
        let stripped = PlaylistFileParser.strippingBOM(text)
        if stripped.range(of: "<!DOCTYPE", options: .caseInsensitive) != nil
            || stripped.range(of: "<!ENTITY", options: .caseInsensitive) != nil {
            throw PlaylistFileImportError.malformedXML
        }
        let data = Data(stripped.utf8)
        let delegate = XSPFParserDelegate(defaultTitle: title)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), !delegate.exceededLimits else {
            throw PlaylistFileImportError.malformedXML
        }
        guard !delegate.tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: delegate.playlistTitle, artist: "XSPF Import", tracks: delegate.tracks)
    }

    private final class XSPFParserDelegate: NSObject, XMLParserDelegate {
        private static let maxDepth = 64
        private static let maxTracks = 10_000
        private static let maxTextBytes = 8_192

        var playlistTitle: String
        var tracks: [ImportedTrack] = []
        var exceededLimits = false

        private var elementStack: [String] = []
        private var currentText = ""
        private var insideTrack = false
        private var trackTitle = ""
        private var trackCreator = ""
        private var trackAlbum = ""
        private var trackDurationSeconds: TimeInterval?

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
            guard elementStack.count < Self.maxDepth else {
                exceededLimits = true
                parser.abortParsing()
                return
            }
            let name = elementName.lowercased()
            elementStack.append(name)
            currentText = ""
            if name == "track" && elementStack.dropLast().last == "tracklist" {
                guard tracks.count < Self.maxTracks else {
                    exceededLimits = true
                    parser.abortParsing()
                    return
                }
                insideTrack = true
                trackTitle = ""
                trackCreator = ""
                trackAlbum = ""
                trackDurationSeconds = nil
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            var bytesUsed = currentText.utf8.count
            guard bytesUsed < Self.maxTextBytes else { return }
            for scalar in string.unicodeScalars {
                let scalarBytes = scalar.utf8.count
                guard bytesUsed + scalarBytes <= Self.maxTextBytes else { break }
                currentText.unicodeScalars.append(scalar)
                bytesUsed += scalarBytes
            }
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
                case "duration": trackDurationSeconds = PlaylistFileParser.boundedDuration(Double(trimmed).map { $0 / 1000.0 })
                default: break
                }
            } else if insideTrack && name == "track" && parent == "tracklist" {
                insideTrack = false
                if !trackTitle.isEmpty {
                    tracks.append(ImportedTrack(
                        title: trackTitle,
                        artist: trackCreator,
                        album: trackAlbum,
                        durationSeconds: trackDurationSeconds,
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
        #"^<!DOCTYPE\s+plist\s+PUBLIC\s+"-//Apple(?: Computer)?//DTD PLIST 1\.0//EN"\s+"#
        + #""https?://www\.apple\.com/DTDs/PropertyList-1\.0\.dtd"\s*>$"#

    static func parseAppleMusicXML(_ text: String, title: String = "Apple Music Library") throws -> ImportedAlbum {
        let stripped = PlaylistFileParser.strippingBOM(text)
        let data = Data(stripped.utf8)
        guard data.count <= PlaylistFileParser.maxFileBytes else {
            throw PlaylistFileImportError.fileTooLarge(data.count)
        }

        let sanitizedData = try sanitizeAppleMusicXML(stripped)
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

        let sortedKeys = sortedTrackKeys(tracksDict.keys)
        var tracks: [ImportedTrack] = []
        tracks.reserveCapacity(tracksDict.count)
        for key in sortedKeys {
            guard let entry = tracksDict[key] as? [String: Any],
                  let track = makeAppleMusicTrack(from: entry) else { continue }
            tracks.append(track)
        }

        guard !tracks.isEmpty else {
            throw PlaylistFileImportError.noSongs
        }
        return ImportedAlbum(title: title, artist: "Apple Music XML", tracks: tracks)
    }

    private static func sanitizeAppleMusicXML(_ stripped: String) throws -> Data {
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
        return Data(sanitizedXML.utf8)
    }

    private static func sortedTrackKeys(_ keys: Dictionary<String, Any>.Keys) -> [String] {
        keys.sorted { lhs, rhs in
            switch (Int(lhs), Int(rhs)) {
            case let (lhsInt?, rhsInt?): return lhsInt < rhsInt
            case (_?, nil): return true
            case (nil, _?): return false
            default: return lhs < rhs
            }
        }
    }

    private static func makeAppleMusicTrack(from entry: [String: Any]) -> ImportedTrack? {
        let trackTitle = (entry["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trackTitle.isEmpty else { return nil }
        let artist = (entry["Artist"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let album = (entry["Album"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let durationSeconds: TimeInterval?
        if let totalMs = entry["Total Time"] as? NSNumber {
            durationSeconds = PlaylistFileParser.boundedDuration(totalMs.doubleValue / 1000.0)
        } else {
            durationSeconds = nil
        }

        let isExplicit = (entry["Explicit"] as? Bool) ?? false

        return ImportedTrack(
            title: trackTitle,
            artist: artist,
            album: album,
            durationSeconds: durationSeconds,
            isExplicit: isExplicit
        )
    }
}
