#if os(macOS)
import AppKit
#endif
import Foundation
import Observation

/// A song identified via Apple Shortcuts (`Recognize Music` action).
public struct RecognizedSong: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let artist: String
    public let artworkURL: URL?
    public let appleMusicURL: URL?
    public let isrc: String?

    public var searchQuery: String {
        artist.isEmpty ? title : "\(title) \(artist)"
    }

    public init(
        id: String = UUID().uuidString,
        title: String,
        artist: String,
        artworkURL: URL? = nil,
        appleMusicURL: URL? = nil,
        isrc: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artworkURL = artworkURL
        self.appleMusicURL = appleMusicURL
        self.isrc = isrc
    }
}

/// Runs Apple's built-in `Recognize Music` (Shazam) silently in the background via `/usr/bin/shortcuts run`.
/// 100% free ($0), no API tokens, no third-party servers, and no Developer ID required.
@MainActor
@Observable
public final class SongRecognizer: NSObject {
    public enum Status: Equatable, Sendable {
        case idle
        case listening
        case matched(RecognizedSong)
        case noMatch
        case failed(String)
    }

    /// Default name of the Apple Shortcut installed on the user's Mac.
    nonisolated public static let defaultShortcutName = "Recognize with KresMusic"

    /// iCloud Shortcut share link opened automatically when the Shortcut is not yet installed.
    /// Paste your updated iCloud link after renaming & fixing the Title/Artist variables.
    nonisolated public static let shortcutInstallURLString = "https://www.icloud.com/shortcuts/50298c3eb68143c89f32c8190333dc9f"

    public private(set) var status: Status = .idle
    public private(set) var inputLevel: Float = 0

    private var runTask: Task<Void, Never>?

    public override init() {
        super.init()
    }

    public func startListening(timeoutSeconds: TimeInterval = 12, shortcutName: String? = nil) {
        runTask?.cancel()
        let resolvedName = (shortcutName ?? UserDefaults.standard.string(forKey: "rush.recognize.shortcutName") ?? Self.defaultShortcutName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolvedName.isEmpty else {
            status = .failed(String(localized: "Invalid Shortcut name. Check Settings › Quick Search."))
            return
        }

        status = .listening
        inputLevel = 0.5

        #if os(macOS)
        runTask = Task { [weak self] in
            let target = await Self.resolveShortcutTarget(named: resolvedName)
            guard !Task.isCancelled, let self else { return }

            guard let target else {
                self.inputLevel = 0
                if let installURL = Self.installShortcutURL() ?? URL(string: "shortcuts://gallery") {
                    NSWorkspace.shared.open(installURL)
                }
                self.status = .failed(
                    String(localized: "Click \"Add Shortcut\" once to install \"\(resolvedName)\", then try again.")
                )
                return
            }

            let output = await Self.runShortcutSilently(target: target, timeoutSeconds: timeoutSeconds)
            guard !Task.isCancelled else { return }

            switch output {
            case .success(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    self.deliverRecognizedQuery(trimmed)
                } else if case .listening = self.status {
                    // Shortcut may have delivered via `kresmusic://recognize?q=...` instead of stdout.
                    self.inputLevel = 0
                    self.status = .idle
                }
            case .failure(let error):
                self.inputLevel = 0
                self.status = .failed(error.localizedDescription)
            }
        }
        #else
        status = .failed(String(localized: "Song recognition via Apple Shortcuts is available on macOS."))
        inputLevel = 0
        #endif
    }

    public func stopListening(resetStatus: Bool = true) {
        runTask?.cancel()
        runTask = nil
        inputLevel = 0
        if resetStatus, case .listening = status {
            status = .idle
        }
    }

    public func reset() {
        runTask?.cancel()
        runTask = nil
        inputLevel = 0
        status = .idle
    }

    /// Called when the Apple Shortcut returns a recognized song via `kresmusic://recognize?q=...` or stdout.
    public func deliverRecognizedQuery(_ rawQuery: String) {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            status = .noMatch
            inputLevel = 0
            return
        }
        let parts = trimmed.split(separator: "—", maxSplits: 1, omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let title = parts.first ?? trimmed
        let artist = parts.count > 1 ? parts[1] : ""
        inputLevel = 0
        status = .matched(RecognizedSong(title: title, artist: artist))
    }

    nonisolated public static func runShortcutURL(name: String) -> URL? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: trimmed)]
        return components.url
    }

    nonisolated public static func installShortcutURL(from raw: String = shortcutInstallURLString) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return nil
        }
        return url
    }

    nonisolated public static let maxCallbackQueryLength = 200

    nonisolated public static func parseCallbackQuery(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == "kresmusic" else { return nil }
        let action = (url.host ?? "").lowercased()
        guard action == "recognize" || action == "search" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        let q = items?.first(where: { $0.name == "q" || $0.name == "query" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let q, !q.isEmpty else { return nil }
        return String(q.prefix(maxCallbackQueryLength))
    }

    /// Parses `shortcuts list --show-identifiers` output (`<name> (<UUID>)`) and returns the
    /// UUID identifier (falling back to the exact name if no identifier suffix is present).
    /// Returning the identifier avoids macOS `Couldn't find shortcut` when duplicates share a name.
    nonisolated public static func parseShortcutIdentifier(from listOutput: String, matching name: String) -> String? {
        for rawLine in listOutput.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line == name {
                return name
            }
            if line.hasSuffix(")"),
               let openParen = line.lastIndex(of: "(") {
                let candidateName = line[..<openParen].trimmingCharacters(in: .whitespacesAndNewlines)
                let idStart = line.index(after: openParen)
                let idEnd = line.index(before: line.endIndex)
                let identifier = line[idStart..<idEnd].trimmingCharacters(in: .whitespacesAndNewlines)
                if candidateName == name, !identifier.isEmpty {
                    return identifier
                }
            }
        }
        return nil
    }

    #if os(macOS)
    nonisolated private static func resolveShortcutTarget(named name: String) async -> String? {
        guard !name.isEmpty, !name.hasPrefix("-") else { return nil }
        return await Task.detached(priority: .utility) {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list", "--show-identifiers"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                let timeoutWork = DispatchWorkItem {
                    if process.isRunning { process.terminate() }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeoutWork)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                timeoutWork.cancel()
                guard process.terminationStatus == 0 else { return nil }
                let list = String(bytes: data, encoding: .utf8) ?? ""
                return parseShortcutIdentifier(from: list, matching: name)
            } catch {
                return nil
            }
        }.value
    }

    nonisolated private static func runShortcutSilently(
        target: String,
        timeoutSeconds: TimeInterval
    ) async -> Result<String, Error> {
        guard !target.isEmpty, !target.hasPrefix("-") else {
            return .failure(NSError(
                domain: "KresMusic.Shortcuts",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid shortcut name.")]
            ))
        }
        return await Task.detached(priority: .userInitiated) {
            let process = Process()
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["run", target]
            process.standardOutput = outPipe
            process.standardError = errPipe

            do {
                try process.run()
            } catch {
                return .failure(error)
            }

            let timeoutWork = DispatchWorkItem {
                if process.isRunning {
                    process.terminate()
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + max(timeoutSeconds, 6), execute: timeoutWork)

            // Drain stdout & stderr concurrently via structured concurrency so a chatty stderr
            // cannot deadlock stdout waiting to close.
            async let outDataTask: Data = Task.detached(priority: .utility) {
                outPipe.fileHandleForReading.readDataToEndOfFile()
            }.value
            async let errDataTask: Data = Task.detached(priority: .utility) {
                errPipe.fileHandleForReading.readDataToEndOfFile()
            }.value
            let (outData, errData) = await (outDataTask, errDataTask)
            process.waitUntilExit()
            timeoutWork.cancel()

            if process.terminationStatus == 0 {
                return .success(String(bytes: outData, encoding: .utf8) ?? "")
            }
            let errText = (String(bytes: errData, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let message = errText.isEmpty
                ? String(localized: "Shortcuts could not recognize the song. Check Microphone permission for Shortcuts.")
                : errText
            return .failure(NSError(domain: "KresMusic.Shortcuts", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: message]))
        }.value
    }
    #endif
}
