import CoreAudio
import Foundation

struct AudioInput: Equatable {
    let id: AudioDeviceID
    let name: String
}

/// The Mac's input devices and its default input. Nothing here records audio.
enum AudioInputs {
    struct SelectionError: Error, CustomStringConvertible {
        let code: OSStatus
        var description: String { "macOS refused the microphone (error \(code)); reconnect it and try again" }
    }

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    static func all() -> [AudioInput] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter(isSelectableInput).compactMap { id in name(of: id).map { AudioInput(id: id, name: $0) } }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func current() -> AudioDeviceID? {
        var address = address(kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    static func select(_ id: AudioDeviceID) throws {
        var address = address(kAudioHardwarePropertyDefaultInputDevice)
        var id = id
        let code = AudioObjectSetPropertyData(system, &address, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
        guard code == noErr else { throw SelectionError(code: code) }
    }

    /// The pad's microphone shows up under its USB name.
    static func title(_ name: String) -> String { name.contains("AU05") ? "VibeKey (\(name))" : name }

    private static func isSelectableInput(_ id: AudioDeviceID) -> Bool {
        var streams = address(kAudioDevicePropertyStreams, scope: kAudioDevicePropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &size) == noErr, size > 0 else { return false }
        var selectable = address(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioDevicePropertyScopeInput)
        var allowed: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &selectable, 0, nil, &size, &allowed) == noErr && allowed != 0
    }

    private static func name(of id: AudioDeviceID) -> String? {
        var address = address(kAudioObjectPropertyName)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
