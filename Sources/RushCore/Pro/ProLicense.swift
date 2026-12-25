import CryptoKit
import Foundation

/// A key that unlocks KresMusic Pro. It is checked on this Mac, so it works without a network and nobody is
/// told about it.
///
/// A key is `KRES-` and a line of letters: eight bytes with the order's number, then a signature over them.
/// Only the holder of the private key can make one; `Scripts/pro-keys.swift` does.
public struct ProLicense: Equatable, Sendable {
    public static let prefix = "KRES-"

    /// Tells one order from another.
    public let number: UInt64

    public init?(key: String, publicKey: Curve25519.Signing.PublicKey) {
        // Mail programs break long lines.
        let text = key.filter { !$0.isWhitespace }
        guard text.uppercased().hasPrefix(Self.prefix),
              let data = Self.data(fromBase64URL: String(text.dropFirst(Self.prefix.count))),
              data.count == 72
        else { return nil }
        let number = data.prefix(8), signature = data.dropFirst(8)
        guard publicKey.isValidSignature(signature, for: Self.message(number)) else { return nil }
        self.number = number.reduce(0) { $0 << 8 | UInt64($1) }
    }

    /// The name of the product is signed too, so that a signature made for something else opens nothing.
    static func message(_ number: some DataProtocol) -> Data { Data("KresMusic Pro 1".utf8) + Data(number) }

    static func key(number: UInt64, privateKey: Curve25519.Signing.PrivateKey) throws -> String {
        let bytes = Data((0..<8).reversed().map { UInt8(truncatingIfNeeded: number >> ($0 * 8)) })
        let all = try bytes + privateKey.signature(for: message(bytes))
        return prefix + all.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_")
    }

    private static func data(fromBase64URL text: String) -> Data? {
        Data(base64Encoded: text.replacing("-", with: "+").replacing("_", with: "/"))
    }
}
