import Foundation
#if os(macOS)
import CoreAudio

final class CoreAudioOutputMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.kresmusic.coreaudio.output", qos: .utility)
    private let queueKey = DispatchSpecificKey<Void>()
    private let onChange: @Sendable (AudioOutputDevice) -> Void
    private var defaultListenerInstalled = false
    private var observedDeviceID: AudioDeviceID = kAudioObjectUnknown
    private var dataSourceListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?

    init(onChange: @escaping @Sendable (AudioOutputDevice) -> Void) {
        self.onChange = onChange
        queue.setSpecific(key: queueKey, value: ())
    }

    deinit {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            removeListenersLocked()
        } else {
            let capturedQueue = queue
            let deviceID = observedDeviceID
            nonisolated(unsafe) let dataBlock = dataSourceListenerBlock
            nonisolated(unsafe) let defaultBlock = defaultDeviceListenerBlock
            let hadDefault = defaultListenerInstalled
            capturedQueue.async {
                Self.removeListeners(
                    on: capturedQueue,
                    deviceID: deviceID,
                    dataBlock: dataBlock,
                    defaultInstalled: hadDefault,
                    defaultBlock: defaultBlock
                )
            }
        }
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.defaultListenerInstalled else { return }
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.refreshObservedDevice()
            }
            let status = AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                self.queue,
                block
            )
            if status == noErr {
                self.defaultListenerInstalled = true
                self.defaultDeviceListenerBlock = block
            }
            self.refreshObservedDevice()
        }
    }

    func stop() {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            removeListenersLocked()
        } else {
            queue.sync {
                removeListenersLocked()
            }
        }
    }

    private func removeListenersLocked() {
        Self.removeListeners(
            on: queue,
            deviceID: observedDeviceID,
            dataBlock: dataSourceListenerBlock,
            defaultInstalled: defaultListenerInstalled,
            defaultBlock: defaultDeviceListenerBlock
        )
        dataSourceListenerBlock = nil
        defaultDeviceListenerBlock = nil
        defaultListenerInstalled = false
        observedDeviceID = kAudioObjectUnknown
    }

    private static func removeListeners(
        on queue: DispatchQueue,
        deviceID: AudioDeviceID,
        dataBlock: AudioObjectPropertyListenerBlock?,
        defaultInstalled: Bool,
        defaultBlock: AudioObjectPropertyListenerBlock?
    ) {
        if deviceID != kAudioObjectUnknown, let dataBlock {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDataSource,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &address, queue, dataBlock)
        }
        if defaultInstalled, let defaultBlock {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                queue,
                defaultBlock
            )
        }
    }

    func currentDevice() -> AudioOutputDevice? {
        let deviceID = Self.defaultOutputDeviceID()
        guard deviceID != kAudioObjectUnknown else { return nil }
        return Self.readDevice(deviceID)
    }

    private func refreshObservedDevice() {
        let deviceID = Self.defaultOutputDeviceID()
        guard deviceID != kAudioObjectUnknown else { return }
        if observedDeviceID != deviceID {
            removeDataSourceListener()
            observedDeviceID = deviceID
            installDataSourceListener(for: deviceID)
        }
        if let device = Self.readDevice(deviceID) {
            onChange(device)
        }
    }

    private func installDataSourceListener(for deviceID: AudioDeviceID) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            let current = Self.defaultOutputDeviceID()
            if let device = Self.readDevice(current) {
                self.onChange(device)
            }
        }
        if AudioObjectAddPropertyListenerBlock(deviceID, &address, queue, block) == noErr {
            dataSourceListenerBlock = block
        }
    }

    private func removeDataSourceListener() {
        guard observedDeviceID != kAudioObjectUnknown, let block = dataSourceListenerBlock else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(observedDeviceID, &address, queue, block)
        dataSourceListenerBlock = nil
    }

    private static func defaultOutputDeviceID() -> AudioDeviceID {
        var deviceID: AudioDeviceID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : kAudioObjectUnknown
    }

    private static func readDevice(_ deviceID: AudioDeviceID) -> AudioOutputDevice? {
        guard deviceID != kAudioObjectUnknown else { return nil }
        let baseUID = readStringProperty(deviceID, selector: kAudioDevicePropertyDeviceUID) ?? "device-\(deviceID)"
        let name = readStringProperty(deviceID, selector: kAudioDevicePropertyDeviceNameCFString) ?? "Audio Output"
        let transportCode = readUInt32Property(
            deviceID,
            selector: kAudioDevicePropertyTransportType,
            scope: kAudioObjectPropertyScopeGlobal
        )
        let transport = mapTransport(transportCode)
        let dataSource = readUInt32Property(
            deviceID,
            selector: kAudioDevicePropertyDataSource,
            scope: kAudioObjectPropertyScopeOutput
        )
        // 'hdpn' (0x6864706e) indicates wired headphones on built-in Apple audio hardware.
        let isWiredHeadphones = dataSource == 0x6864_706E || name.localizedCaseInsensitiveContains("headphone")
        let scopedId = (transport == .builtIn && isWiredHeadphones) ? "\(baseUID)#headphones" : baseUID
        return AudioOutputDevice(
            id: scopedId,
            name: name,
            transport: transport,
            isWiredHeadphones: isWiredHeadphones
        )
    }

    private static func mapTransport(_ code: UInt32?) -> AudioOutputTransport {
        switch code {
        case kAudioDeviceTransportTypeBuiltIn:
            return .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return .bluetooth
        case kAudioDeviceTransportTypeUSB:
            return .usb
        case kAudioDeviceTransportTypeAirPlay:
            return .airPlay
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return .hdmiOrDisplay
        default:
            return .other
        }
    }

    private static func readStringProperty(_ deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &cfStr)
        guard status == noErr, let value = cfStr?.takeRetainedValue() else { return nil }
        let trimmed = (value as String).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func readUInt32Property(
        _ deviceID: AudioDeviceID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }
}
#endif
