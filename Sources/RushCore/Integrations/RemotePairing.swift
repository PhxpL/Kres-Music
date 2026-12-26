import CryptoKit
import Foundation

/// A phone that may control the player. Its key stays on the phone; the Mac keeps a fingerprint.
public struct PairedPhone: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let pairedAt: Date
    let keyHash: String
}

/// Decides who may use the phone remote.
///
/// The QR code holds a one-time code that the phone swaps for a key of its own, so a photo of an
/// old code opens nothing. The PIN is the way in for phones that cannot scan.
public struct RemotePairing: Sendable {
    public enum Access: Equatable, Sendable {
        case phone(UUID)
        case pin
        /// Someone at a party. They never control the player.
        case guest(UUID)
        /// A read-only Smart TV browser showing Party Karaoke while a party is live.
        case tvStage
        /// A browser on the Mac itself, which needs no key.
        case thisMac
    }

    public static let codeLifetime: TimeInterval = 120

    public var pin: String
    public private(set) var phones: [PairedPhone]
    private var offer: (code: String, expires: Date)?

    public init(pin: String, phones: [PairedPhone] = []) {
        self.pin = pin
        self.phones = phones
    }

    /// A new code for the QR picture. The one before it stops working.
    public mutating func offerCode(at now: Date = .now) -> String {
        let code = Self.randomText(bytes: 16)
        offer = (code, now + Self.codeLifetime)
        return code
    }

    public mutating func withdrawCode() {
        offer = nil
    }

    /// Swaps a scanned code or the PIN for a key. Nil when neither is right.
    public mutating func redeem(_ secret: String, name: String, at now: Date = .now) -> String? {
        if let offer, offer.code == secret {
            self.offer = nil
            guard now <= offer.expires else { return nil }
        } else if secret != pin {
            return nil
        }
        let key = Self.randomText(bytes: 32)
        phones.append(PairedPhone(id: UUID(), name: name, pairedAt: now, keyHash: Self.hash(key)))
        if phones.count > 32 {
            phones.removeFirst(phones.count - 32)
        }
        return key
    }

    public func access(with credential: String) -> Access? {
        if credential == pin { return .pin }
        let hash = Self.hash(credential)
        return phones.first { $0.keyHash == hash }.map { .phone($0.id) }
    }

    public mutating func remove(_ id: UUID) {
        phones.removeAll { $0.id == id }
    }

    /// Only names from this list are ever shown, whatever the browser claims to be.
    public static func deviceName(userAgent: String) -> String {
        ["iPhone", "iPad", "Android"].first(where: userAgent.contains) ?? "Browser"
    }

    static func hash(_ key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Random letters and digits that need no escaping in a link.
    static func randomText(bytes count: Int) -> String {
        let bytes = SymmetricKey(size: .init(bitCount: count * 8)).withUnsafeBytes { Data($0) }
        return bytes.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Locks a device out after too many different wrong guesses, so the PIN cannot be tried through.
public struct GuessLimiter: Sendable {
    private static let maxGuesses = 10
    private static let lockout: TimeInterval = 300

    private var records: [String: (guesses: Set<String>, lockedUntil: Date?)] = [:]

    public init() {}

    public func isLocked(_ host: String, at now: Date = .now) -> Bool {
        records[host]?.lockedUntil.map { $0 > now } ?? false
    }

    /// Only different guesses count, so a phone that keeps trying an old key is not locked out.
    public mutating func recordFailure(from host: String, offered: [String], at now: Date = .now) {
        if records.count > 256 {
            records = records.filter { $0.value.lockedUntil.map { $0 > now } ?? true }
            if records.count >= 256 {
                let excess = records.count - 255
                for key in records.keys.prefix(excess) {
                    records.removeValue(forKey: key)
                }
            }
        }
        var record = records[host] ?? ([], nil)
        if let lockedUntil = record.lockedUntil, lockedUntil <= now { record = ([], nil) }
        record.guesses.formUnion(offered)
        if record.guesses.count >= Self.maxGuesses { record.lockedUntil = now + Self.lockout }
        records[host] = record
    }

    public mutating func recordSuccess(from host: String) {
        records[host] = nil
    }

    public mutating func reset() {
        records.removeAll()
    }
}
