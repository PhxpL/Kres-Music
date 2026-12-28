import Foundation
import Testing
@testable import RushCore

struct SongRecognizerShortcutsTests {
    @Test func buildsRunShortcutURLWithEncoding() {
        let url = SongRecognizer.runShortcutURL(name: "Recognize with KresMusic")
        #expect(url?.scheme == "shortcuts")
        #expect(url?.host == "run-shortcut")
        #expect(url?.absoluteString.contains("Recognize%20with%20KresMusic") == true)
    }

    @Test func rejectsEmptyShortcutName() {
        #expect(SongRecognizer.runShortcutURL(name: "   ") == nil)
    }

    @Test func validatesInstallShortcutURLRequiresHTTPS() {
        #expect(SongRecognizer.installShortcutURL(from: "https://www.icloud.com/shortcuts/abc123")?.scheme == "https")
        #expect(SongRecognizer.installShortcutURL(from: "http://www.icloud.com/shortcuts/abc123") == nil)
        #expect(SongRecognizer.installShortcutURL(from: "file:///tmp/test.shortcut") == nil)
        #expect(SongRecognizer.installShortcutURL(from: "") == nil)
    }

    @Test func parsesKresMusicCallbackURL() {
        let recognize = URL(string: "kresmusic://recognize?q=Blinding%20Lights%20The%20Weeknd")!
        #expect(SongRecognizer.parseCallbackQuery(recognize) == "Blinding Lights The Weeknd")

        let search = URL(string: "kresmusic://search?query=Starboy")!
        #expect(SongRecognizer.parseCallbackQuery(search) == "Starboy")

        let other = URL(string: "https://example.com/?q=Starboy")!
        #expect(SongRecognizer.parseCallbackQuery(other) == nil)
    }
}
