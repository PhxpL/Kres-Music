import Foundation
import Network
import Observation

/// Non-intrusive banner shown when Data Saver activates automatically on a Hotspot or metered network.
struct DataSaverNotice: Identifiable, Equatable {
    let id = UUID()
    let isHotspot: Bool

    var title: String {
        String(localized: "Data Saver On")
    }

    var subtitle: String {
        isHotspot
            ? String(localized: "Hotspot detected. You can turn this off in Settings.")
            : String(localized: "Low Data Mode detected. You can turn this off in Settings.")
    }
}

/// Manages automatic & manual Battery Saver (macOS Low Power Mode) and
/// Data Saver (Personal Hotspot / expensive / constrained networks).
@MainActor
@Observable
final class PowerAndDataSaver {
    private static let batteryAutoKey = "rush.batterySaver.auto"
    private static let batteryManualKey = "rush.batterySaver.enabled"
    private static let dataAutoKey = "rush.dataSaver.auto"
    private static let dataManualKey = "rush.dataSaver.enabled"

    // User preferences (persisted)
    var batterySaverAutoEnabled: Bool {
        didSet {
            save(batterySaverAutoEnabled, Self.batteryAutoKey)
            notifyStateChanged()
        }
    }
    var batterySaverManual: Bool {
        didSet {
            save(batterySaverManual, Self.batteryManualKey)
            notifyStateChanged()
        }
    }
    var dataSaverAutoEnabled: Bool {
        didSet {
            save(dataSaverAutoEnabled, Self.dataAutoKey)
            notifyStateChanged()
        }
    }
    var dataSaverManual: Bool {
        didSet {
            save(dataSaverManual, Self.dataManualKey)
            notifyStateChanged()
        }
    }

    // Live OS signals (runtime only)
    private(set) var isSystemLowPowerMode: Bool = false
    private(set) var isNetworkExpensive: Bool = false
    private(set) var isNetworkConstrained: Bool = false

    var isHotspotOrMetered: Bool {
        isNetworkExpensive || isNetworkConstrained
    }

    var isBatterySaverAutoActive: Bool {
        batterySaverAutoEnabled && isSystemLowPowerMode && !batterySaverManual
    }

    var isBatterySaverActive: Bool {
        batterySaverManual || (batterySaverAutoEnabled && isSystemLowPowerMode)
    }

    var isDataSaverAutoActive: Bool {
        dataSaverAutoEnabled && isHotspotOrMetered && !dataSaverManual
    }

    var isDataSaverActive: Bool {
        dataSaverManual || (dataSaverAutoEnabled && isHotspotOrMetered)
    }

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onDataSaverAutoActivated: ((_ isHotspot: Bool) -> Void)?

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private var isApplying = false
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private let monitorQueue = DispatchQueue(label: "com.kresmusic.powerdata", qos: .utility)
    @ObservationIgnored private var powerObserver: NSObjectProtocol?
    @ObservationIgnored private var hasStarted = false

    init(store: UserDefaults = .standard) {
        self.store = store
        self.batterySaverAutoEnabled = true
        self.batterySaverManual = false
        self.dataSaverAutoEnabled = true
        self.dataSaverManual = false
        reload()
    }

    func reload() {
        isApplying = true
        defer { isApplying = false }
        batterySaverAutoEnabled = store.object(forKey: Self.batteryAutoKey) as? Bool ?? true
        batterySaverManual = store.bool(forKey: Self.batteryManualKey)
        dataSaverAutoEnabled = store.object(forKey: Self.dataAutoKey) as? Bool ?? true
        dataSaverManual = store.bool(forKey: Self.dataManualKey)
        notifyStateChanged()
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        // Read initial Low Power Mode immediately.
        applySystemState(
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            expensive: isNetworkExpensive,
            constrained: isNetworkConstrained
        )

        powerObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            MainActor.assumeIsolated {
                guard let self else { return }
                self.applySystemState(
                    lowPower: lowPower,
                    expensive: self.isNetworkExpensive,
                    constrained: self.isNetworkConstrained
                )
            }
        }

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            let expensive = satisfied && path.isExpensive
            let constrained = satisfied && path.isConstrained
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.applySystemState(
                    lowPower: self.isSystemLowPowerMode,
                    expensive: expensive,
                    constrained: constrained
                )
            }
        }
        pathMonitor = monitor
        monitor.start(queue: monitorQueue)
    }

    func stop() {
        pathMonitor?.cancel()
        pathMonitor = nil
        if let powerObserver {
            NotificationCenter.default.removeObserver(powerObserver)
            self.powerObserver = nil
        }
        hasStarted = false
    }

    /// Updates detected OS power & network state and triggers the Hotspot notice once per transition.
    func applySystemState(lowPower: Bool, expensive: Bool, constrained: Bool) {
        let wasMetered = isHotspotOrMetered
        let changed = isSystemLowPowerMode != lowPower
            || isNetworkExpensive != expensive
            || isNetworkConstrained != constrained

        isSystemLowPowerMode = lowPower
        isNetworkExpensive = expensive
        isNetworkConstrained = constrained

        if changed {
            notifyStateChanged()
        }

        let isNowMetered = expensive || constrained
        if Self.shouldNotifyDataSaverAutoEnable(
            wasMetered: wasMetered,
            isNowMetered: isNowMetered,
            autoEnabled: dataSaverAutoEnabled,
            manualEnabled: dataSaverManual
        ) {
            onDataSaverAutoActivated?(expensive)
        }
    }

    static func shouldNotifyDataSaverAutoEnable(
        wasMetered: Bool,
        isNowMetered: Bool,
        autoEnabled: Bool,
        manualEnabled: Bool
    ) -> Bool {
        !wasMetered && isNowMetered && autoEnabled && !manualEnabled
    }

    private func notifyStateChanged() {
        guard !isApplying else { return }
        onChange?()
    }

    private func save(_ value: Bool, _ key: String) {
        guard !isApplying else { return }
        store.set(value, forKey: key)
    }
}
