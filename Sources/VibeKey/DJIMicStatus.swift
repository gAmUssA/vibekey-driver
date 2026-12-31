import AppKit
import CoreAudio
import CoreBluetooth
import IOBluetooth
import IOKit.hid
import VibeKeyCore

/// A read-only inventory. Opening the settings window must not claim a receiver or open a radio channel.
struct DJIMicStatus: Equatable {
    enum Access { case unknown, denied, allowed }
    enum LinkStatus {
        case needsAccess, absent, multiple, detected, audioInUse, connecting, listening, verified, failed
    }

    var access: Access = .unknown
    var devices: Int?
    var accessibility = false
    var headset = false
    var battery: Int?

    /// An OS connection alone tells us nothing about delivery of Link presses.
    @MainActor
    func linkStatus(for mic: DJIMicController) -> LinkStatus {
        if mic.linkFailed { return .failed }
        if mic.ready {
            return mic.testCount > 0 || mic.reusingTest || mic.enabled ? .verified : .listening
        }
        if mic.listening { return .connecting }
        guard access == .allowed, let devices else { return .needsAccess }
        if devices == 0 { return .absent }
        if devices > 1 { return .multiple }
        if mic.source == .mic2Bluetooth && headset { return .audioInUse }
        return .detected
    }

    @MainActor
    static func read(_ source: DJIMicSource) -> Self {
        var status = Self(accessibility: AXIsProcessTrusted())
        if source == .mic2Bluetooth {
            status.headset = mic2IsAudioRoute()
            switch CBManager.authorization {
            case .allowedAlways:
                status.access = .allowed
                let devices = DJIMic2Listener.connectedDevices()
                status.devices = devices.count
                if devices.count == 1, let name = devices.first?.name {
                    status.battery = accessoryBattery(name)
                }
            case .notDetermined: break
            default: status.access = .denied
            }
        } else {
            switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
            case kIOHIDAccessTypeGranted:
                status.access = .allowed
                let devices = DJIUSBListener.receivers(for: source)
                status.devices = devices.count
                if devices.count == 1, let device = devices.first {
                    status.battery = percent(IOHIDDeviceGetProperty(device, "BatteryPercent" as CFString))
                }
            case kIOHIDAccessTypeDenied: status.access = .denied
            default: break
            }
        }
        return status
    }

    static func percent(_ value: Any?) -> Int? {
        guard let number = value as? Int, (0...100).contains(number) else { return nil }
        return number
    }

    /// Only display a charge reported by macOS for the matching device. No battery queries to the mic.
    private static func accessoryBattery(_ name: String) -> Int? {
        var iterator: io_iterator_t = 0
        let matching = IOServiceMatching("AppleDeviceManagementHIDEventService")
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(entry, key as CFString, nil, 0)?.takeRetainedValue()
            }
            if property("Product") as? String == name { return percent(property("BatteryPercent")) }
        }
        return nil
    }

    private static func mic2IsAudioRoute() -> Bool {
        let selectors = [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice,
                         kAudioHardwarePropertyDefaultSystemOutputDevice]
        let system = AudioObjectID(kAudioObjectSystemObject)
        return selectors.contains { selector in
            var key = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
            var device = AudioObjectID(0)
            var size = UInt32(MemoryLayout.size(ofValue: device))
            guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &device) == 0, device != 0 else {
                return false
            }
            key.mSelector = kAudioObjectPropertyName
            var value: Unmanaged<CFString>?
            size = UInt32(MemoryLayout.size(ofValue: value))
            guard AudioObjectGetPropertyData(device, &key, 0, nil, &size, &value) == 0, let value else { return false }
            return DJIMic2Stream.matches(name: value.takeRetainedValue() as String)
        }
    }
}

enum DJISystemPane: String {
    case sound = "com.apple.Sound-Settings.extension"
    case bluetooth = "com.apple.BluetoothSettings"
    case bluetoothPrivacy = "com.apple.preference.security?Privacy_Bluetooth"
    case monitoring = "com.apple.preference.security?Privacy_ListenEvent"
    case accessibility = "com.apple.preference.security?Privacy_Accessibility"

    var title: String {
        switch self {
        case .sound: "Sound Settings…"
        case .bluetooth: "Bluetooth Settings…"
        case .bluetoothPrivacy: "Bluetooth Access…"
        case .monitoring: "Input Monitoring…"
        case .accessibility: "Accessibility Settings…"
        }
    }

    @MainActor
    func open() {
        if self == .accessibility && AXIsProcessTrustedWithOptions(
            ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        ) { return }
        if let url = URL(string: "x-apple.systempreferences:" + rawValue) {
            NSWorkspace.shared.open(url)
        }
    }
}
