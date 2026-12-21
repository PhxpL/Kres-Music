import SwiftUI
import KresMusicIOS

@main
struct KresMusicAppEntry: App {
    private let wrapped = KresMusicIOSApp()

    var body: some Scene {
        wrapped.body
    }
}
