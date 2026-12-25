#if os(macOS)
import AppKit

/// The layer of the window server above the lock screen. macOS has no public way to draw there, so this looks
/// the calls up while running: where Apple removes one, the lock screen stays as it always was.
@MainActor
enum LockScreenSpace {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private struct Calls {
        let mainConnection: MainConnection
        let create: Create
        let setLevel: SetLevel
        let show: Show
        let addWindows: AddWindows
    }

    /// Notifications use this level over the lock screen, which itself is at 300.
    private static let level: Int32 = 400

    private static let calls: Calls? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let mainConnection = dlsym(library, "SLSMainConnectionID"),
              let create = dlsym(library, "SLSSpaceCreate"),
              let setLevel = dlsym(library, "SLSSpaceSetAbsoluteLevel"),
              let show = dlsym(library, "SLSShowSpaces"),
              let addWindows = dlsym(library, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        return Calls(
            mainConnection: unsafeBitCast(mainConnection, to: MainConnection.self),
            create: unsafeBitCast(create, to: Create.self),
            setLevel: unsafeBitCast(setLevel, to: SetLevel.self),
            show: unsafeBitCast(show, to: Show.self),
            addWindows: unsafeBitCast(addWindows, to: AddWindows.self)
        )
    }()

    /// Made the first time a song is shown on the lock screen, and kept: there is one per launch.
    private static let space: (connection: Int32, id: Int32)? = {
        guard let calls else { return nil }
        let connection = calls.mainConnection()
        let id = calls.create(connection, 1, 0)
        guard id != 0, calls.setLevel(connection, id, level) == 0 else { return nil }
        // Its result says nothing: macOS 27 returns another number each time, also when it worked.
        _ = calls.show(connection, [id] as CFArray)
        return (connection, id)
    }()

    static var isAvailable: Bool { calls != nil }

    /// Lifts a window that is already on screen over the lock screen.
    static func raise(_ window: NSWindow) -> Bool {
        guard let calls, let space, window.windowNumber > 0 else { return false }
        // 7 takes it out of every kind of space it was in.
        _ = calls.addWindows(space.connection, space.id, [window.windowNumber] as CFArray, 7)
        return true
    }
}
#endif
