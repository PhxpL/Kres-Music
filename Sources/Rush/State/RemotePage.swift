import Foundation

/// The phone remote's page, in the app's language.
enum RemotePage {
    /// Every text on the page. WebRemote/index.html has the same words in English and swaps them
    /// for these; a text that is missing here simply stays English.
    private static var texts: [String: String] {
        [
            "Connecting…": String(localized: "Connecting…"),
            "Connected": String(localized: "Connected"),
            "Disconnected": String(localized: "Disconnected"),
            "Connect This Phone": String(localized: "Connect This Phone"),
            "Scan the code in KresMusic → Settings → Phone Remote with your camera, or type the 6-digit PIN shown there.":
                String(localized: "Scan the code in KresMusic → Settings → Phone Remote with your camera, or type the 6-digit PIN shown there."),
            "6-digit PIN": String(localized: "6-digit PIN"),
            "Connect": String(localized: "Connect"),
            "That PIN is not right. After 10 wrong tries, wait 5 minutes.":
                String(localized: "That PIN is not right. After 10 wrong tries, wait 5 minutes."),
            "This code was already used or is too old. Scan the new one in KresMusic.":
                String(localized: "This code was already used or is too old. Scan the new one in KresMusic."),
            "Now Playing": String(localized: "Now Playing"),
            "Queue": String(localized: "Queue"),
            "Lyrics": String(localized: "Lyrics"),
            "Not Playing": String(localized: "Not Playing"),
            "Like": String(localized: "Like"),
            "Shuffle": String(localized: "Shuffle"),
            "Previous": String(localized: "Previous"),
            "Play/Pause": String(localized: "Play/Pause"),
            "Next": String(localized: "Next"),
            "Repeat": String(localized: "Repeat"),
            "Volume": String(localized: "Volume"),
            "Queue is empty": String(localized: "Queue is empty"),
            "No lyrics available": String(localized: "No lyrics available")
        ]
    }

    static func load() -> Data? {
        let bundled = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "WebRemote")
        let source = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("WebRemote/index.html")
        guard let page = try? String(contentsOf: bundled ?? source, encoding: .utf8),
              let encoded = try? JSONSerialization.data(withJSONObject: texts) else { return nil }
        let language = Locale.current.language
        let direction = language.characterDirection == .rightToLeft ? "rtl" : "ltr"
        return Data(page
            // JSON inside a script must not be able to close it.
            .replacing("/*texts*/{}", with: String(decoding: encoded, as: UTF8.self).replacing("</", with: "<\\/"))
            .replacing("<html lang=\"en\">", with: "<html lang=\"\(language.minimalIdentifier)\" dir=\"\(direction)\">")
            .utf8)
    }
}
