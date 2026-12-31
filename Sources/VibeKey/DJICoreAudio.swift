import CoreAudio
import Foundation
import VibeKeyCore

private extension DJIAudioRoute {
    var selector: AudioObjectPropertySelector {
        switch self {
        case .input: kAudioHardwarePropertyDefaultInputDevice
        case .output: kAudioHardwarePropertyDefaultOutputDevice
        case .alerts: kAudioHardwarePropertyDefaultSystemOutputDevice
        }
    }
}

@MainActor
final class DJICoreAudio: DJIAudioSystem {
    static let shared = DJICoreAudio()
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var observer: AudioObjectPropertyListenerBlock?
    private var observed: [AudioObjectPropertySelector] = []

    func start() {
        guard observer == nil else { return }
        let callback: AudioObjectPropertyListenerBlock = { _, _ in
            // Core Audio dispatches these property listeners to the main queue.
            MainActor.assumeIsolated { DJIMicAudio.shared.refresh() }
        }
        observer = callback
        for selector in DJIAudioRoute.allCases.map(\.selector) + [kAudioHardwarePropertyDevices] {
            var key = address(selector)
            if AudioObjectAddPropertyListenerBlock(system, &key, .main, callback) == noErr {
                observed.append(selector)
            }
        }
        DJIMicAudio.shared.refresh()
    }

    func stop() {
        guard let observer else { return }
        for selector in observed {
            var key = address(selector)
            AudioObjectRemovePropertyListenerBlock(system, &key, .main, observer)
        }
        observed.removeAll()
        self.observer = nil
    }

    func current(_ role: DJIAudioRoute) -> DJIAudioDevice? {
        guard let id = number(system, role.selector) else { return nil }
        return endpoint(id)
    }

    func available(_ device: DJIAudioDevice, for role: DJIAudioRoute) -> Bool {
        guard !device.isMic2, !device.uid.isEmpty, endpoint(device.id) == device,
              number(device.id, kAudioDevicePropertyDeviceIsAlive) == 1 else { return false }
        let capability = role == .alerts
            ? kAudioDevicePropertyDeviceCanBeDefaultSystemDevice : kAudioDevicePropertyDeviceCanBeDefaultDevice
        let scope = role == .input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        return number(device.id, capability, scope: scope) == 1
    }

    func select(_ device: DJIAudioDevice, for role: DJIAudioRoute) -> Bool {
        guard available(device, for: role), current(role)?.isMic2 == true else { return false }
        var key = address(role.selector)
        var id = device.id
        let size = UInt32(MemoryLayout.size(ofValue: id))
        return AudioObjectSetPropertyData(system, &key, 0, nil, size, &id) == noErr
    }

    /// macOS may have the Bluetooth link before it publishes either headset endpoint.
    func state(for name: String) -> DJIMic2Gate.Audio {
        let matching = devices().filter { id in
            guard let label = string(id, kAudioObjectPropertyName),
                  label.caseInsensitiveCompare(name) == .orderedSame else { return false }
            return number(id, kAudioDevicePropertyDeviceIsAlive) == 1
        }
        guard !matching.isEmpty else { return .absent }
        if DJIAudioRoute.allCases.contains(where: { role in
            guard let device = number(system, role.selector) else { return false }
            return matching.contains(device)
        }) { return .routed }
        if matching.contains(where: { number($0, kAudioDevicePropertyDeviceIsRunningSomewhere) == 1 }) {
            return .busy
        }
        return .idle
    }

    private func endpoint(_ id: AudioObjectID) -> DJIAudioDevice? {
        guard id != kAudioObjectUnknown, let name = string(id, kAudioObjectPropertyName) else { return nil }
        return DJIAudioDevice(id: id, uid: string(id, kAudioDevicePropertyDeviceUID) ?? "", name: name)
    }

    private func devices() -> [AudioObjectID] {
        var key = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyData(system, &key, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private func address(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func number(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var key = address(selector, scope: scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &key, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var key = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &key, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
