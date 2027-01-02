import Foundation

public struct AutoEqFilter: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Equatable, Codable {
        case peaking = "PK"
        case lowShelf = "LS"
        case highShelf = "HS"
        case highPass = "HP"
        case lowPass = "LP"
    }

    public let kind: Kind
    public let frequencyHz: Double
    public let gainDb: Double
    public let q: Double

    public init(kind: Kind, frequencyHz: Double, gainDb: Double, q: Double) {
        self.kind = kind
        self.frequencyHz = frequencyHz
        self.gainDb = gainDb
        self.q = q
    }
}

public struct AutoEqProfile: Sendable, Equatable, Codable {
    public static let isoBandsHz: [Double] = [31.25, 62.5, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]

    public let name: String
    public let preampDb: Double
    public let filters: [AutoEqFilter]

    public init(name: String, preampDb: Double, filters: [AutoEqFilter]) {
        self.name = name
        self.preampDb = preampDb
        self.filters = filters
    }

    /// Extra attenuation needed so positive filter boosts do not clip.
    public var headroomAttenuationDb: Double {
        let maxBoost = filters.map(\.gainDb).max() ?? 0
        let needed = max(0, maxBoost)
        return max(needed, abs(min(0, preampDb)))
    }

    /// Projects parametric filters onto the 10-band ISO equalizer, clamped to `[-12, 12] dB`.
    public func bandGains10() -> [Float] {
        Self.isoBandsHz.map { center in
            let logCenter = log2(center)
            var sum = 0.0
            for filter in filters {
                guard filter.frequencyHz > 0, filter.q > 0 else { continue }
                let logDist = abs(logCenter - log2(filter.frequencyHz))
                let bandwidthOctaves = max(0.25, 1.4 / filter.q)
                switch filter.kind {
                case .peaking:
                    sum += filter.gainDb * exp(-pow(logDist / bandwidthOctaves, 2))
                case .lowShelf:
                    sum += logCenter <= log2(filter.frequencyHz) ? filter.gainDb : filter.gainDb * exp(-pow(logDist / bandwidthOctaves, 2))
                case .highShelf:
                    sum += logCenter >= log2(filter.frequencyHz) ? filter.gainDb : filter.gainDb * exp(-pow(logDist / bandwidthOctaves, 2))
                case .highPass:
                    if logCenter < log2(filter.frequencyHz) {
                        sum -= min(12.0, (log2(filter.frequencyHz) - logCenter) * 6.0)
                    }
                case .lowPass:
                    if logCenter > log2(filter.frequencyHz) {
                        sum -= min(12.0, (logCenter - log2(filter.frequencyHz)) * 6.0)
                    }
                }
            }
            return Float(min(max(sum, -12.0), 12.0))
        }
    }
}

public enum AutoEqParserError: Error, Equatable, Sendable {
    case payloadTooLarge
    case tooManyLines
    case noValidFilters
    case invalidFilter(line: Int)
}

/// Parses standard AutoEq ParametricEQ `.txt` files with strict size, line, and numeric bounds.
public enum AutoEqProfileParser {
    public static let maxBytes = 64 * 1024
    public static let maxLines = 64
    public static let maxFilters = 20

    public static func parse(_ text: String, name: String = "Custom AutoEq") throws -> AutoEqProfile {
        guard text.utf8.count <= maxBytes else { throw AutoEqParserError.payloadTooLarge }
        let lines = text.split(whereSeparator: \.isNewline)
        guard lines.count <= maxLines else { throw AutoEqParserError.tooManyLines }

        var preampDb = 0.0
        var filters: [AutoEqFilter] = []
        let cleanName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))

        for (index, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.lowercased().hasPrefix("preamp:") {
                if let value = parseNumber(after: "preamp:", in: line), (-24.0...12.0).contains(value) {
                    preampDb = value
                }
                continue
            }

            if line.lowercased().hasPrefix("filter") {
                let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
                guard let onIdx = parts.firstIndex(where: { $0.uppercased() == "ON" || $0.uppercased() == "OFF" }) else {
                    throw AutoEqParserError.invalidFilter(line: index + 1)
                }
                if parts[onIdx].uppercased() == "OFF" { continue }
                guard filters.count < maxFilters,
                      onIdx + 1 < parts.count,
                      let kind = parseKind(parts[onIdx + 1]),
                      let fc = valueAfter("FC", in: parts), (10.0...24_000.0).contains(fc),
                      let q = valueAfter("Q", in: parts), (0.1...20.0).contains(q)
                else {
                    throw AutoEqParserError.invalidFilter(line: index + 1)
                }
                let gain: Double
                if kind == .highPass || kind == .lowPass {
                    gain = valueAfter("GAIN", in: parts) ?? 0.0
                    guard (-24.0...24.0).contains(gain) else { throw AutoEqParserError.invalidFilter(line: index + 1) }
                } else {
                    guard let parsedGain = valueAfter("GAIN", in: parts), (-24.0...24.0).contains(parsedGain) else {
                        throw AutoEqParserError.invalidFilter(line: index + 1)
                    }
                    gain = parsedGain
                }
                filters.append(AutoEqFilter(kind: kind, frequencyHz: fc, gainDb: gain, q: q))
            }
        }

        guard !filters.isEmpty else { throw AutoEqParserError.noValidFilters }
        return AutoEqProfile(
            name: cleanName.isEmpty ? "Custom AutoEq" : cleanName,
            preampDb: preampDb,
            filters: filters
        )
    }

    private static func parseKind(_ token: String) -> AutoEqFilter.Kind? {
        switch token.uppercased() {
        case "PK", "PEQ": return .peaking
        case "LS", "LSC", "LSQ": return .lowShelf
        case "HS", "HSC", "HSQ": return .highShelf
        case "HP", "HPQ": return .highPass
        case "LP", "LPQ": return .lowPass
        default: return nil
        }
    }

    private static func valueAfter(_ key: String, in parts: [String]) -> Double? {
        guard let idx = parts.firstIndex(where: { $0.uppercased() == key }), idx + 1 < parts.count else { return nil }
        guard let val = Double(parts[idx + 1]), val.isFinite else { return nil }
        return val
    }

    private static func parseNumber(after prefix: String, in line: String) -> Double? {
        guard let range = line.range(of: prefix, options: .caseInsensitive) else { return nil }
        let tail = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard let token = tail.split(whereSeparator: \.isWhitespace).first,
              let val = Double(token), val.isFinite else { return nil }
        return val
    }
}
