#!/usr/bin/env swift
// Makes keys for KresMusic Pro. Run it on your own Mac:
//
//   swift Scripts/pro-keys.swift setup      makes the pair of keys, once, and shows the public one
//   swift Scripts/pro-keys.swift new 5      makes five keys to sell
//
// The private key is kept in ~/.kresmusic-pro/private-key and must never leave this Mac, except for a backup
// in a safe place. Whoever has it can make keys. Never commit it or send it to anyone.

import CryptoKit
import Foundation

let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".kresmusic-pro")
let file = folder.appendingPathComponent("private-key")

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(1)
}

func privateKey() -> Curve25519.Signing.PrivateKey {
    guard let text = try? String(contentsOf: file, encoding: .utf8),
          let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data)
    else { fail("There is no private key yet. Run: swift Scripts/pro-keys.swift setup") }
    return key
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "setup":
    if !FileManager.default.fileExists(atPath: file.path) {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        let made = FileManager.default.createFile(
            atPath: file.path, contents: Data(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString().utf8),
            attributes: [.posixPermissions: 0o600]
        )
        if !made { fail("The private key could not be saved.") }
    }
    print("Public key, for publicKey in Sources/KresUI/State/ProAccess.swift:")
    print(privateKey().publicKey.rawRepresentation.base64EncodedString())
case "new":
    let key = privateKey()
    guard let count = Int(arguments.dropFirst().first ?? "1"), (1...1000).contains(count) else { fail("How many? 1 to 1000.") }
    for _ in 0..<count {
        // The same shape as ProLicense reads.
        let number = Data((0..<8).map { _ in UInt8.random(in: .min ... .max) })
        let all = try number + key.signature(for: Data("KresMusic Pro 1".utf8) + number)
        print("KRES-" + all.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_"))
    }
default:
    fail("Use: swift Scripts/pro-keys.swift setup | new [count]")
}
