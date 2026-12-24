import Foundation

/// The app's own language. macOS keeps it in the same place as its per-app language setting and
/// reads it when the app starts.
enum AppLanguage {
    static let choices: [(code: String, name: String)] = Bundle.main.localizations
        .filter { $0 != "Base" }
        .map { code in
            let locale = Locale(identifier: code)
            let name = locale.localizedString(forIdentifier: code) ?? code
            return (code, name.prefix(1).capitalized(with: locale) + name.dropFirst())
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    /// Nil follows the Mac.
    static var chosen: String? {
        get {
            guard let code = (domain["AppleLanguages"] as? [String])?.first else { return nil }
            return Bundle.preferredLocalizations(from: choices.map(\.code), forPreferences: [code]).first
        }
        set {
            if let newValue {
                UserDefaults.standard.set([newValue], forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            }
        }
    }

    /// macOS mirrors an app only when the whole Mac is set to a right-to-left language, so a language
    /// chosen just for KresMusic has to say so. Call before the first window is made.
    static func applyWritingDirection() {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let isRightToLeft = Locale.Language(identifier: code).characterDirection == .rightToLeft
        for key in ["AppleTextDirection", "NSForceRightToLeftWritingDirection"]
        where UserDefaults.standard.bool(forKey: key) != isRightToLeft {
            UserDefaults.standard.set(isRightToLeft, forKey: key)
        }
    }

    private static var domain: [String: Any] {
        Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:)) ?? [:]
    }
}
