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
            "No lyrics available": String(localized: "No lyrics available"),

            // Party guests
            "Join as Guest": String(localized: "Join as Guest"),
            "Open My Remote": String(localized: "Open My Remote"),
            "What's your name?": String(localized: "What's your name?"),
            "Everyone at the party sees it next to your songs.":
                String(localized: "Everyone at the party sees it next to your songs."),
            "Your name": String(localized: "Your name"),
            "Join the Party": String(localized: "Join the Party"),
            "Add Songs": String(localized: "Add Songs"),
            "Search for a song": String(localized: "Search for a song"),
            "This code no longer works. Scan the host's code again.":
                String(localized: "This code no longer works. Scan the host's code again."),
            "The party is full": String(localized: "The party is full"),
            "Enter your name first": String(localized: "Enter your name first"),
            "You have 10 songs waiting. Add more once one has played.":
                String(localized: "You have 10 songs waiting. Add more once one has played."),
            "Already in the queue": String(localized: "Already in the queue"),
            "The search did not work. Try again.": String(localized: "The search did not work. Try again."),
            "That song is no longer there": String(localized: "That song is no longer there"),
            "The host does not answer. Check that you are on the same Wi-Fi.":
                String(localized: "The host does not answer. Check that you are on the same Wi-Fi."),
            "The party is over. Thanks for coming!": String(localized: "The party is over. Thanks for coming!"),
            "The host removed you from the party.": String(localized: "The host removed you from the party."),
            "This phone already controls KresMusic.": String(localized: "This phone already controls KresMusic."),
            "Added": String(localized: "Added"),
            "Added by %@": String(localized: "Added by %@"),
            "Add to Queue": String(localized: "Add to Queue"),
            "Remove": String(localized: "Remove"),
            "No results": String(localized: "No results"),
            "Cheer": String(localized: "Cheer")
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

    static func loadTV() -> Data? {
        let bundled = Bundle.main.url(forResource: "tv", withExtension: "html", subdirectory: "WebRemote")
        let source = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("WebRemote/tv.html")
        guard let data = try? Data(contentsOf: bundled ?? source) else { return nil }
        return data
    }
}
