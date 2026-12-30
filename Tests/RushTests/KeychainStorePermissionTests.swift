import Foundation
import Testing
@testable import RushCore

@Suite("KeychainStore Permission Hardening")
struct KeychainStorePermissionTests {
    @Test("Credential files enforce 0700 dir, 0600 file, exclude from backup, and delete cleanly")
    func permissionsAndBackupExclusion() throws {
        let account = "test.permission.audit.\(UUID().uuidString)"
        let secret = "dummy-secret-value-not-real"
        defer { KeychainStore.delete(forAccount: account) }

        #expect(KeychainStore.saveData(Data(secret.utf8), forAccount: account))
        #expect(KeychainStore.loadString(forAccount: account) == secret)

        let fm = FileManager.default
        let dirAttrs = try fm.attributesOfItem(atPath: KeychainStore.directoryURL.path)
        let dirPerms = (dirAttrs[.posixPermissions] as? NSNumber)?.intValue
        #expect(dirPerms == 0o700)

        let safeName = account.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? account
        let fileURL = KeychainStore.directoryURL.appendingPathComponent(safeName, isDirectory: false)
        let fileAttrs = try fm.attributesOfItem(atPath: fileURL.path)
        let filePerms = (fileAttrs[.posixPermissions] as? NSNumber)?.intValue
        #expect(filePerms == 0o600)

        let resourceValues = try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(resourceValues.isExcludedFromBackup == true)

        // Overwrite should preserve 0600 permissions.
        #expect(KeychainStore.saveData(Data("updated-dummy".utf8), forAccount: account))
        let updatedAttrs = try fm.attributesOfItem(atPath: fileURL.path)
        let updatedPerms = (updatedAttrs[.posixPermissions] as? NSNumber)?.intValue
        #expect(updatedPerms == 0o600)

        KeychainStore.delete(forAccount: account)
        #expect(KeychainStore.loadData(forAccount: account) == nil)
        #expect(!fm.fileExists(atPath: fileURL.path))
    }
}
