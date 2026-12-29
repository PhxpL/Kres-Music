import Foundation

/// Evens out what a model of headphones does to the sound, so that music is nearer to how it was mixed.
///
/// The gains are the ten-band results of AutoEq by Jaakko Pasanen (MIT), from measurements by the
/// person or site in `source`. See THIRD_PARTY_NOTICES.md. No headphone maker takes part in this.
public struct HeadphoneCorrection: Identifiable, Equatable, Sendable {
    public static let frequencies: [Double] = [31.25, 62.5, 125, 250, 500, 1000, 2000, 4000, 8000, 16_000]
    static let q = 1.41

    public let name: String
    public let source: String
    /// In dB, one for each of `frequencies`.
    public let gains: [Double]

    public var id: String { name }

    public static func named(_ name: String?) -> HeadphoneCorrection? {
        guard let name else { return nil }
        return all.first { $0.name == name }
    }

    /// Best-effort AutoEq match for a connected CoreAudio output device name
    /// (for example, "Leo's AirPods Pro 2" -> "Apple AirPods Pro 2", or "WH-1000XM5" -> "Sony WH-1000XM5").
    public static func match(deviceName: String?) -> HeadphoneCorrection? {
        guard let deviceName else { return nil }
        let normalizedDevice = normalizeForMatch(deviceName)
        guard !normalizedDevice.isEmpty else { return nil }
        let paddedDevice = " \(normalizedDevice) "
        let compactDevice = normalizedDevice.replacingOccurrences(of: " ", with: "")

        var best: (profile: HeadphoneCorrection, score: Int)?
        for profile in all {
            for candidate in matchAliases(for: profile.name) {
                let isBoundaryMatch = paddedDevice.contains(" \(candidate.text) ")
                let compactCandidate = candidate.text.replacingOccurrences(of: " ", with: "")
                let isCompactMatch = compactCandidate.count >= 5 && compactDevice.contains(compactCandidate)
                guard isBoundaryMatch || isCompactMatch else { continue }
                let score = candidate.weight + (isBoundaryMatch ? 10 : 0)
                if best == nil || score > best!.score {
                    best = (profile, score)
                }
            }
        }
        return best?.profile
    }

    private static let brandPrefixes = [
        "apple ", "beats ", "sony ", "bose ", "sennheiser ",
        "samsung ", "audio technica ", "beyerdynamic ", "akg ",
        "jbl ", "bowers wilkins ", "anker ", "nothing "
    ]

    private static func matchAliases(for profileName: String) -> [(text: String, weight: Int)] {
        let full = normalizeForMatch(profileName)
        var aliases: [(text: String, weight: Int)] = [(full, full.count + 50)]
        for prefix in brandPrefixes where full.hasPrefix(prefix) {
            let stripped = String(full.dropFirst(prefix.count))
            let tokenCount = stripped.split(separator: " ").count
            let hasDigits = stripped.contains(where: \.isNumber)
            // Keep bare model names only when multi-word or model-numbered (e.g. "wh 1000xm5", "hd 650", not "ear").
            if tokenCount >= 2 || (hasDigits && stripped.count >= 4) {
                aliases.append((stripped, stripped.count))
            }
            break
        }
        return aliases
    }

    private static func normalizeForMatch(_ raw: String) -> String {
        let lowered = raw
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "&", with: " ")
            .lowercased()
        var scalars = String.UnicodeScalarView()
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) || scalar == "'" {
                scalars.append(scalar)
            } else {
                scalars.append(" ")
            }
        }
        let tokens = String(scalars)
            .split(separator: " ")
            .map(String.init)
            .filter { token in
                // Drop owner possessives like "leo's" and generic transport suffixes.
                !token.hasSuffix("'s") && !token.hasSuffix("s'") && token != "bluetooth" && token != "bt"
            }
        return tokens.joined(separator: " ")
    }

    /// Apple and Beats first, then the other makers.
    public static let all: [HeadphoneCorrection] = [
        .init(name: "Apple AirPods Max", source: "oratory1990", gains: [-4.1, -0.9, -1.6, -2.1, -0.4, -2.9, 1.6, 2.9, 4.3, -10.6]),
        .init(name: "Apple AirPods Pro", source: "crinacle", gains: [2.9, 1.7, 1.8, 0.3, -4.7, -0.8, -1.5, 2.3, 5.3, 0.4]),
        .init(name: "Apple AirPods Pro 2", source: "Harpo", gains: [0.3, 0.9, -0.6, -3.1, -2.3, 2.6, -0.6, 3.5, 1.6, 4.0]),
        .init(name: "Apple AirPods 3", source: "Super Review", gains: [7.6, 1.2, -2.0, -0.5, 2.5, 0.3, -3.1, 1.2, 1.2, 2.5]),
        .init(name: "Apple AirPods 4", source: "Rtings", gains: [2.7, -2.2, -1.3, -2.3, -0.3, -2.1, -1.3, 7.6, 0.2, -4.7]),
        .init(name: "Beats Studio Pro", source: "Rtings", gains: [-4.7, 3.0, -1.4, 4.1, 1.6, -0.4, -3.0, 0.8, -3.8, -0.1]),
        .init(name: "Beats Solo 4", source: "Rtings", gains: [1.7, 0.7, 1.3, 1.7, 2.0, -2.1, 1.7, -3.9, -1.4, 4.1]),
        .init(name: "Beats Fit Pro", source: "Rtings", gains: [-1.3, -0.6, 0.9, 1.7, 1.6, -0.3, -1.7, -1.0, -1.2, 2.8]),
        .init(name: "Sony WH-1000XM5", source: "oratory1990", gains: [-3.7, -1.6, -5.2, -3.3, 1.3, 1.8, 5.3, -2.4, 1.3, 9.0]),
        .init(name: "Sony WH-1000XM4", source: "oratory1990", gains: [-4.3, -1.8, -5.8, -1.4, 0.5, -0.6, 6.0, -0.8, 1.0, -2.2]),
        .init(name: "Sony WF-1000XM5", source: "oratory1990", gains: [2.0, 0.1, -2.2, -1.9, 1.0, 1.2, -1.5, 1.5, 0.9, 4.8]),
        .init(name: "Sony WF-1000XM4", source: "oratory1990", gains: [-0.8, -1.2, -3.4, -3.3, -1.8, -0.5, 1.0, 1.6, 6.4, 10.8]),
        .init(name: "Bose QuietComfort Ultra", source: "Kuulokenurkka", gains: [-12.0, -7.1, -4.7, -0.2, 3.1, -0.2, 0.5, 0.8, -0.8, -2.0]),
        .init(name: "Bose QuietComfort Ultra Earbuds", source: "DHRME", gains: [-6.6, -0.9, 0.5, 2.0, 0.9, 6.0, -8.2, 2.7, -5.0, 2.9]),
        .init(name: "Bose QuietComfort 45", source: "oratory1990", gains: [-1.4, -1.2, -2.1, -0.9, 0.7, 2.0, -0.9, -1.3, 1.0, -10.0]),
        .init(name: "Sennheiser Momentum 4 Wireless", source: "oratory1990", gains: [-9.8, -2.8, -3.8, -2.8, 1.2, -1.1, 6.3, -0.7, 0.4, 0.8]),
        .init(name: "Sennheiser HD 600", source: "oratory1990", gains: [6.9, 3.3, -1.1, -1.6, 0.6, -0.8, 0.1, -1.0, 3.9, -6.5]),
        .init(name: "Sennheiser HD 650", source: "oratory1990", gains: [7.0, 2.6, -1.2, -2.2, 0.5, -1.0, 0.7, -1.2, 5.1, -3.6]),
        .init(name: "Sennheiser HD 560S", source: "oratory1990", gains: [5.9, 1.6, 0.0, -1.0, 0.8, -1.6, 0.8, -1.3, 3.5, -8.1]),
        .init(name: "Samsung Galaxy Buds2 Pro", source: "oratory1990", gains: [-2.4, 0.5, -0.3, -0.7, 0.0, 0.2, 0.6, -1.9, 2.6, -7.9]),
        .init(name: "Samsung Galaxy Buds3 Pro", source: "DHRME", gains: [-2.1, -0.7, -0.6, 0.5, 2.9, -1.3, -2.7, 2.9, -0.8, -6.4]),
        .init(name: "Audio-Technica ATH-M50x", source: "oratory1990", gains: [0.0, 0.4, -5.3, 0.7, 1.9, -1.0, 0.6, 0.4, 2.8, -9.3]),
        .init(name: "beyerdynamic DT 770 Pro", source: "oratory1990", gains: [-4.1, -1.4, -1.8, 2.6, -0.4, -0.5, 0.1, 3.2, -4.1, -10.2]),
        .init(name: "beyerdynamic DT 990 Pro", source: "oratory1990", gains: [6.0, 0.6, -1.8, -1.3, 3.4, 1.0, 0.9, 0.3, -5.4, -12.0]),
        .init(name: "AKG K371", source: "oratory1990", gains: [-3.0, 1.2, -1.4, -1.8, 0.8, -0.8, -0.3, 3.0, -0.2, 4.8]),
        .init(name: "JBL Tune 720BT", source: "kr0mka", gains: [2.7, -4.0, -2.5, 1.3, -3.5, 4.0, 0.4, -0.1, -0.2, -11.4]),
        .init(name: "Bowers & Wilkins Px7 S2", source: "oratory1990", gains: [-3.9, -0.7, -6.5, -2.1, 3.0, 0.2, 3.5, 1.7, -1.9, 1.1]),
        .init(name: "Anker Soundcore Space Q45", source: "oratory1990", gains: [-7.9, -2.5, -4.2, 1.7, -0.2, -2.7, 0.6, 2.2, 2.7, -8.5]),
        .init(name: "Nothing Ear", source: "DHRME", gains: [1.4, 1.5, 0.8, -0.1, -1.7, 0.8, 0.1, 0.3, 0.7, -0.8])
    ]
}
