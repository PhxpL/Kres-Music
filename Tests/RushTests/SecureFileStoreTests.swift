import CryptoKit
import Foundation
import Testing
@testable import RushCore

@Suite("SecureFileStore and sha256Hex")
struct SecureFileStoreTests {
    @Test("writeAtomic enforces 0700 dir, 0600 file, overwrite safety, and backup exclusion")
    func writeAtomicHardening() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("kres-secure-store-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let target = base.appendingPathComponent("state.json", isDirectory: false)
        try SecureFileStore.writeAtomic(Data("first".utf8), to: target)
        #expect(try Data(contentsOf: target) == Data("first".utf8))

        let fm = FileManager.default
        let dirPerms = (try fm.attributesOfItem(atPath: base.path)[.posixPermissions] as? NSNumber)?.intValue
        let filePerms = (try fm.attributesOfItem(atPath: target.path)[.posixPermissions] as? NSNumber)?.intValue
        #expect(dirPerms == 0o700)
        #expect(filePerms == 0o600)
        #expect(try target.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)

        try SecureFileStore.writeAtomic(Data("second".utf8), to: target)
        #expect(try Data(contentsOf: target) == Data("second".utf8))
        let updatedPerms = (try fm.attributesOfItem(atPath: target.path)[.posixPermissions] as? NSNumber)?.intValue
        #expect(updatedPerms == 0o600)
    }

    @Test("sha256Hex matches CryptoKit reference digest")
    func sha256MatchesReference() {
        let sample = "KresMusic-test-payload-🎵"
        let expected = SHA256.hash(data: Data(sample.utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(sample.sha256Hex == expected)
        #expect(sample.sha256Hex.count == 64)
        #expect(Data("".utf8).sha256Hex == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }
}
