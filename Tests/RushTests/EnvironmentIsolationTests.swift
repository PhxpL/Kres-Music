import Foundation
import KresShared
@testable import RushCore
import Testing

@Suite("Environment isolation")
struct EnvironmentIsolationTests {
    @Test("Missing or unknown Info.plist key defaults safely to production")
    func defaultsToProduction() {
        #expect(KresEnvironment.resolve(from: nil) == .production)
        #expect(KresEnvironment.resolve(from: [:]) == .production)
        #expect(KresEnvironment.resolve(from: [KresEnvironment.infoPlistKey: "unknown"]) == .production)
    }

    @Test("Parses all supported CI/CD environments case-insensitively")
    func parsesEnvironments() {
        #expect(KresEnvironment.resolve(from: [KresEnvironment.infoPlistKey: "preview"]) == .preview)
        #expect(KresEnvironment.resolve(from: [KresEnvironment.infoPlistKey: "STAGING"]) == .staging)
        #expect(KresEnvironment.resolve(from: [KresEnvironment.infoPlistKey: " Pentest "]) == .pentest)
        #expect(KresEnvironment.resolve(from: [KresEnvironment.infoPlistKey: "production"]) == .production)
    }

    @Test("Each environment has a distinct data folder, bundle ID, widget kind, and command prefix")
    func distinctIdentifiers() {
        let envs = KresEnvironment.allCases
        #expect(Set(envs.map(\.appFolderName)).count == envs.count)
        #expect(Set(envs.map(\.bundleID)).count == envs.count)
        #expect(Set(envs.map(\.widgetKind)).count == envs.count)
        #expect(Set(envs.map(\.commandPrefix)).count == envs.count)
    }

    @Test("Non-production app bundles stay isolated from Production Application Support")
    func appFoldersIsolated() {
        let appURL = URL(fileURLWithPath: "/Applications/KresMusic.app")
        #expect(AppFolder.name(bundleURL: appURL, environment: .production) == "KresMusic")
        #expect(AppFolder.name(bundleURL: appURL, environment: .preview) == "KresMusic Preview")
        #expect(AppFolder.name(bundleURL: appURL, environment: .staging) == "KresMusic Staging")
        #expect(AppFolder.name(bundleURL: appURL, environment: .pentest) == "KresMusic Pentest")
        #expect(AppFolder.name(bundleURL: URL(fileURLWithPath: "/usr/bin/swiftpm"), environment: .staging) == "KresMusic Tests")
    }

    @Test("Widget folder and command notifications stay isolated per environment")
    func widgetAndCommandsIsolated() {
        #expect(KresWidgetLink.folder(for: .production).path.hasSuffix("/Library/Application Support/KresMusic/widget"))
        #expect(KresWidgetLink.folder(for: .preview).path.hasSuffix("/Library/Application Support/KresMusic Preview/widget"))
        #expect(KresWidgetLink.folder(for: .staging).path.hasSuffix("/Library/Application Support/KresMusic Staging/widget"))
        #expect(KresWidgetLink.folder(for: .pentest).path.hasSuffix("/Library/Application Support/KresMusic Pentest/widget"))

        #expect(PlayerCommand.playPause.notification(for: .production).rawValue == "com.kresmusic.player.command.playPause")
        #expect(PlayerCommand.playPause.notification(for: .pentest).rawValue == "com.kresmusic.player.pentest.command.playPause")
    }

    @Test("Only production checks for latest release; pentest flags side effects off")
    func environmentPolicies() {
        #expect(KresEnvironment.production.checksProductionUpdates)
        #expect(!KresEnvironment.preview.checksProductionUpdates)
        #expect(!KresEnvironment.staging.checksProductionUpdates)
        #expect(!KresEnvironment.pentest.checksProductionUpdates)

        #expect(!KresEnvironment.production.disablesExternalSideEffects)
        #expect(KresEnvironment.pentest.disablesExternalSideEffects)
    }
}
