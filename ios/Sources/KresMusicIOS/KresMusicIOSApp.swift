import SwiftUI
import RushCore
import KresCoreBindings

public struct KresMusicIOSApp: App {
    @State private var audio = DualDeckAudioEngine.shared

    public init() {}

    public var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(audio)
        }
    }
}
