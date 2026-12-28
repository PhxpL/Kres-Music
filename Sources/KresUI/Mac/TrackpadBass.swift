#if os(macOS)
import AppKit
import RushCore

/// Taps the trackpad with the drums, for a finger that rests on it.
///
/// Talks to the trackpad through MultitouchSupport, which is private to macOS, so every part is looked up
/// while the app runs and nothing happens where one is missing. The way in is adapted from Tactile (MIT);
/// see THIRD_PARTY_NOTICES.md.
@MainActor
final class TrackpadBass {
    static let shared = TrackpadBass()

    private let listener = UUID()
    private var watching: Task<Void, Never>?
    private var tapping: Task<Void, Never>?

    func start(appState: AppState) {
        watching?.cancel()
        watching = Task { [weak self] in
            for await isOn in Observations({
                appState.extras.trackpadBass
                    && appState.engine.isPlaying
                    && !appState.reduceMotionOverride
                    && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }) {
                self?.update(isOn: isOn, appState: appState)
            }
        }
    }

    /// One tap, to feel the strength while it is being chosen.
    func tryOut(strength: Double) {
        Trackpads.shared?.refresh()
        tap(strength: strength)
    }

    private func update(isOn: Bool, appState: AppState) {
        tapping?.cancel()
        tapping = nil
        guard isOn else { return MusicPulse.shared.stop(listener) }
        // A trackpad may have been connected since the last song.
        Trackpads.shared?.refresh()
        guard Trackpads.shared?.hasActuators == true else {
            MusicPulse.shared.stop(listener)
            return
        }
        MusicPulse.shared.start(listener)
        tapping = Task { [weak self] in
            var lastBeat: Int?
            while !Task.isCancelled {
                let moment = MusicPulse.shared.moment()
                if let last = lastBeat, moment.beatCount > last {
                    self?.tap(strength: appState.extras.trackpadBassStrength * (0.6 + 0.4 * Double(min(moment.bass, 1))))
                }
                lastBeat = moment.beatCount
                try? await Task.sleep(for: .milliseconds(12))
            }
        }
    }

    private func tap(strength: Double) {
        guard let trackpads = Trackpads.shared else {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            return
        }
        trackpads.tap(scale: Float(0.35 + 0.95 * min(max(strength, 0), 1)))
    }
}

/// Every connected trackpad that can tap.
@MainActor
private final class Trackpads {
    static let shared = Trackpads()

    private typealias Create = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias Open = @convention(c) (UnsafeMutableRawPointer) -> Int32
    /// The trackpad, the kind of tap, flags, and scales of strength and length.
    private typealias Actuate = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32
    private typealias List = @convention(c) () -> Unmanaged<CFArray>?
    private typealias DeviceID = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32

    /// The strong click among the taps the trackpad knows.
    private static let strongTap: Int32 = 6

    private let create: Create
    private let open: Open
    private let close: Open
    private let actuate: Actuate
    private let list: List
    private let deviceID: DeviceID
    private var actuators: [UInt64: UnsafeMutableRawPointer] = [:]

    private init?() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let library = dlopen(path, RTLD_NOW),
              let create = dlsym(library, "MTActuatorCreateFromDeviceID"),
              let open = dlsym(library, "MTActuatorOpen"),
              let close = dlsym(library, "MTActuatorClose"),
              let actuate = dlsym(library, "MTActuatorActuate"),
              let list = dlsym(library, "MTDeviceCreateList"),
              let deviceID = dlsym(library, "MTDeviceGetDeviceID")
        else { return nil }
        self.create = unsafeBitCast(create, to: Create.self)
        self.open = unsafeBitCast(open, to: Open.self)
        self.close = unsafeBitCast(close, to: Open.self)
        self.actuate = unsafeBitCast(actuate, to: Actuate.self)
        self.list = unsafeBitCast(list, to: List.self)
        self.deviceID = unsafeBitCast(deviceID, to: DeviceID.self)
        refresh()
    }

    /// Opened anew, because one that slept or was unplugged stops answering under the same number.
    func refresh() {
        guard let devices = list()?.takeRetainedValue() as? [AnyObject] else { return }
        for actuator in actuators.values {
            _ = close(actuator)
            Unmanaged<AnyObject>.fromOpaque(actuator).release()
        }
        actuators = [:]
        for device in devices {
            var id: UInt64 = 0
            guard deviceID(Unmanaged.passUnretained(device).toOpaque(), &id) == 0, id != 0, actuators[id] == nil,
                  let actuator = create(id)
            else { continue }
            if open(actuator) == 0 {
                actuators[id] = actuator
            } else {
                // A mouse, or another device that can't tap.
                Unmanaged<AnyObject>.fromOpaque(actuator).release()
            }
        }
    }

    var hasActuators: Bool { !actuators.isEmpty }

    func tap(scale: Float) {
        for actuator in actuators.values { _ = actuate(actuator, Self.strongTap, 0, scale, 0) }
    }
}
#endif
