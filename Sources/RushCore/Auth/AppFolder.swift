import Foundation
import KresShared

/// Where the app keeps its database and sign-in.
public enum AppFolder {
    public static let url: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent(name(bundleURL: Bundle.main.bundleURL), isDirectory: true)
    }()

    /// A test run signs out, which must not reach the real sign-in. The app is told apart by being an app and
    /// not by its id, because the id changes when somebody signs the iPhone app again to install it.
    /// Non-production bundles (`preview`, `staging`, `pentest`) use isolated folders next to Production.
    static func name(bundleURL: URL, environment: KresEnvironment = .current) -> String {
        bundleURL.pathExtension == "app" ? environment.appFolderName : "KresMusic Tests"
    }
}
