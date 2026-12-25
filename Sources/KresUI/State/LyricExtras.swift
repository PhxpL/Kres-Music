import Foundation
import KresCoreBindings
import Observation
import RushCore
import Translation

/// What is shown in small letters under the lyrics: how a line is said, and what it means.
@MainActor
@Observable
final class LyricExtras {
    struct Line: Equatable {
        var reading: String?
        var translation: String?

        var isEmpty: Bool { reading == nil && translation == nil }
    }

    /// Everything the extra lines depend on. The lyrics panel starts over when any of it changes.
    struct Request: Equatable {
        var document: LyricDocument?
        var showsReading: Bool
        var showsTranslation: Bool
        var target: String
        var asksGoogle: Bool
        var keepsTranslations: Bool
    }

    enum Problem: Equatable {
        case alreadyInTarget, notDownloaded, failed
    }

    var showsReading = UserDefaults.standard.bool(forKey: "rush.lyricsReading") {
        didSet { UserDefaults.standard.set(showsReading, forKey: "rush.lyricsReading") }
    }
    var showsTranslation = UserDefaults.standard.bool(forKey: "rush.lyricsTranslation") {
        didSet {
            UserDefaults.standard.set(showsTranslation, forKey: "rush.lyricsTranslation")
            // Turning it on again is a way to be asked about the download again.
            if showsTranslation && !oldValue {
                declinedPairs = []
                askedPairs = []
            }
            wasJustTurnedOn = showsTranslation
        }
    }
    /// `nil` follows the language of the app.
    var chosenTarget = UserDefaults.standard.string(forKey: "rush.lyricsTranslationLanguage") {
        didSet { UserDefaults.standard.set(chosenTarget, forKey: "rush.lyricsTranslationLanguage") }
    }
    /// Never sends lyrics to Google, also when Apple cannot translate them.
    var staysOnDevice = UserDefaults.standard.bool(forKey: "rush.lyricsTranslationOnDevice") {
        didSet { UserDefaults.standard.set(staysOnDevice, forKey: "rush.lyricsTranslationOnDevice") }
    }
    /// Languages whose download was turned down, so that a new song does not ask again.
    private var declinedPairs = Set(UserDefaults.standard.stringArray(forKey: "rush.lyricsTranslationDeclined") ?? []) {
        didSet { UserDefaults.standard.set(declinedPairs.sorted(), forKey: "rush.lyricsTranslationDeclined") }
    }

    /// Apple's question can be closed with Done and nothing downloaded, so it comes up once per launch.
    private var askedPairs: Set<String> = []

    private(set) var isTranslating = false
    private(set) var problem: Problem?
    /// Set while Apple has to ask for a download, which only a view can do.
    private(set) var download: TranslationSession.Configuration?

    private var document: LyricDocument?
    private var readings: [String?] = []
    private var translations: [String?] = []
    /// The language `translations` is complete in, so that another setting does not start it over.
    private var translatedInto: String?
    /// "Already in your language" answers a click. Said under every song, it would only be in the way.
    private var wasJustTurnedOn = false
    private var downloadAnswer: CheckedContinuation<Bool, Never>?
    /// Tells a late answer to an old question from one to the question that is up now.
    private(set) var downloadNumber = 0

    /// What Apple can translate to, and what people can pick.
    static let targets = [
        "ar", "da", "de", "en", "es", "fi", "fr", "he", "hi", "id", "it", "ja", "ko", "ms", "nb", "nl", "pl", "pt-BR", "ru", "sv",
        "th", "tr", "uk", "vi", "zh-Hans", "zh-Hant"
    ]

    static func name(of target: String) -> String {
        Locale(identifier: target).localizedString(forIdentifier: target)?.localizedCapitalized ?? target
    }

    var target: String {
        if let chosenTarget { return chosenTarget }
        let language = Locale.current.language
        guard let code = language.languageCode?.identifier else { return "en" }
        if code == "zh" { return language.script?.identifier == "Hant" ? "zh-Hant" : "zh-Hans" }
        return code == "pt" ? "pt-BR" : code
    }

    /// Empty while the lines on hand are for other lyrics.
    func lines(for document: LyricDocument) -> [Line] {
        guard self.document == document else { return [] }
        return document.lines.indices.map { index in
            Line(
                reading: showsReading && readings.indices.contains(index) ? readings[index] : nil,
                translation: showsTranslation && translations.indices.contains(index) ? translations[index] : nil
            )
        }
    }

    func load(_ request: Request) async {
        problem = nil
        isTranslating = false
        if document != request.document {
            document = request.document
            readings = []
            translatedInto = nil
        }
        if translatedInto != request.target {
            translatedInto = nil
            translations = []
        }
        guard let document = request.document else { return }
        let texts = document.lines.map { $0.alignment == .instrumental ? "" : $0.text }

        if request.showsReading, readings.isEmpty {
            let found = await Self.findReadings(of: texts)
            guard !Task.isCancelled else { return }
            readings = found ?? []
        }
        guard request.showsTranslation, translatedInto == nil else { return }
        isTranslating = true
        // A load that was replaced leaves this to the one that replaced it.
        defer { if !Task.isCancelled { isTranslating = false } }
        await translate(texts, request)
    }

    private func translate(_ texts: [String], _ request: Request) async {
        let target = request.target
        if let saved = await LyricTranslationStore.shared.translation(of: texts, into: target) {
            guard !Task.isCancelled else { return }
            translations = saved
            translatedInto = target
            wasJustTurnedOn = false
            return
        }
        let parts = await Self.findParts(of: texts).filter { !LyricLanguage.isSame($0.language, as: target) }
        guard !Task.isCancelled else { return }
        guard !parts.isEmpty else {
            if wasJustTurnedOn { problem = .alreadyInTarget }
            wasJustTurnedOn = false
            return
        }

        var result = [String?](repeating: nil, count: texts.count)
        var failure: Problem?
        for part in parts {
            let lines = part.lines.map { texts[$0] }
            var translated: [String]?
            if await isReady(from: part.language, to: target, waits: !request.asksGoogle) {
                translated = try? await Self.translateOnDevice(lines, from: part.language, to: target)
                if translated == nil { failure = .failed }
            } else {
                failure = .notDownloaded
            }
            guard !Task.isCancelled else { return }
            if translated == nil, request.asksGoogle {
                translated = await Self.askGoogle(lines, target: target)
                failure = translated == nil ? .failed : nil
            }
            guard !Task.isCancelled else { return }
            for (line, text) in zip(part.lines, translated ?? []) where text != texts[line] { result[line] = text }
            translations = result
            if failure != nil { break }
        }
        problem = failure
        wasJustTurnedOn = false
        if failure == nil { translatedInto = target }
        if failure == nil, request.keepsTranslations {
            await LyricTranslationStore.shared.save(result, of: texts, into: target)
        }
    }

    // MARK: - Apple's translation

    /// Whether Apple can translate this pair now, after asking for the download if it has to.
    private func isReady(from source: String, to target: String, waits: Bool) async -> Bool {
        let pair = "\(source)>\(target)"
        switch await Self.status(from: source, to: target) {
        case .installed: return true
        case .supported: break
        default: return false
        }
        guard !Task.isCancelled, !declinedPairs.contains(pair), !askedPairs.contains(pair) else { return false }
        guard await askForDownload(from: source, to: target) else {
            if !Task.isCancelled { declinedPairs.insert(pair) }
            return false
        }
        askedPairs.insert(pair)
        // The answer can come before the download ends. Google can fill that gap, if it may.
        for _ in 0..<(waits ? 60 : 1) {
            if await Self.status(from: source, to: target) == .installed { return true }
            guard waits, (try? await Task.sleep(for: .seconds(2))) != nil else { break }
        }
        return false
    }

    private func askForDownload(from source: String, to target: String) async -> Bool {
        finishDownload(downloadNumber, accepted: false)
        downloadNumber += 1
        let number = downloadNumber
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(returning: false)
                    return
                }
                downloadAnswer = continuation
                download = .init(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
            }
        } onCancel: {
            Task { @MainActor in self.finishDownload(number, accepted: false) }
        }
    }

    /// The view that showed Apple's question calls this with the answer.
    func finishDownload(_ number: Int, accepted: Bool) {
        guard number == downloadNumber else { return }
        download = nil
        downloadAnswer?.resume(returning: accepted)
        downloadAnswer = nil
    }

    @concurrent
    private nonisolated static func status(from source: String, to target: String) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
    }

    @concurrent
    private nonisolated static func translateOnDevice(_ lines: [String], from source: String, to target: String) async throws -> [String] {
        let session = TranslationSession(
            installedSource: Locale.Language(identifier: source), target: Locale.Language(identifier: target)
        )
        let answers = try await session.translations(from: lines.map { TranslationSession.Request(sourceText: $0) })
        return answers.map(\.targetText)
    }

    // MARK: - Off the main thread

    @concurrent
    private nonisolated static func findReadings(of texts: [String]) async -> [String?]? {
        LyricReading.readings(of: texts)
    }

    @concurrent
    private nonisolated static func findParts(of texts: [String]) async -> [LyricLanguage.Part] {
        LyricLanguage.parts(of: texts)
    }

    private static func askGoogle(_ lines: [String], target: String) async -> [String]? {
        let document = FfiLyricsDocument(provider: "", syncType: "plain", lines: lines.map {
            FfiLyricLine(timeMs: 0, endMs: 0, text: $0, isBackground: false, words: [])
        })
        // Google's own name for Norwegian.
        let answer = try? await RustCoreBridge.shared.translateLyrics(document: document, targetLang: target == "nb" ? "no" : target)
        guard let answer, answer.lines.count == lines.count else { return nil }
        return answer.lines.map(\.text)
    }
}
