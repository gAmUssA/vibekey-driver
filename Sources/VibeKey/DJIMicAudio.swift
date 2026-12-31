import Foundation
import Observation
import VibeKeyCore

enum DJIAudioRoute: String, CaseIterable {
    // Changing the normal output can also move the alert output. Recheck alerts second.
    case output = "Output"
    case alerts = "Alerts"
    case input = "Input"
}

struct DJIAudioDevice: Equatable {
    let id: UInt32
    let uid: String
    let name: String
    var isMic2: Bool { DJIMic2Stream.matches(name: name) }
}

struct DJIAudioChange: Equatable {
    let role: DJIAudioRoute
    let mic: DJIAudioDevice
    let destination: DJIAudioDevice
}

@MainActor
protocol DJIAudioSystem: AnyObject {
    func current(_ role: DJIAudioRoute) -> DJIAudioDevice?
    func available(_ device: DJIAudioDevice, for role: DJIAudioRoute) -> Bool
    func select(_ device: DJIAudioDevice, for role: DJIAudioRoute) -> Bool
}

/// Remember the last non-Mic 2 default for each role in memory only. Observers never set defaults.
@MainActor @Observable
final class DJIMicAudio {
    static let shared = DJIMicAudio(system: DJICoreAudio.shared)

    private let system: any DJIAudioSystem
    private var previous: [DJIAudioRoute: DJIAudioDevice] = [:]
    private(set) var routed = false
    private(set) var offer: [DJIAudioChange]?
    private(set) var problem: String?

    init(system: any DJIAudioSystem) { self.system = system }

    func refresh() {
        var changes: [DJIAudioChange] = []
        var affected = 0
        for role in DJIAudioRoute.allCases {
            guard let current = system.current(role) else { continue }
            if current.isMic2 {
                affected += 1
                if let destination = previous[role], system.available(destination, for: role) {
                    changes.append(DJIAudioChange(role: role, mic: current, destination: destination))
                }
            } else {
                previous[role] = current
            }
        }
        routed = affected > 0
        let singleMic = Set(changes.map { $0.mic.name.uppercased() }).count == 1
        let proposal = singleMic && changes.count == affected ? changes : nil
        if proposal != offer { offer = proposal }
        if !routed { problem = nil }
    }

    /// Called only by the visible Restore Audio button, with the exact destinations the user saw.
    func restore(_ displayed: [DJIAudioChange]) {
        refresh()
        guard !displayed.isEmpty, displayed == offer else {
            if routed { problem = "Audio devices changed. Check the current choices in Sound settings." }
            return
        }
        problem = nil
        for change in displayed {
            guard system.current(change.role) == change.mic else { continue }
            guard system.available(change.destination, for: change.role),
                  system.select(change.destination, for: change.role) else {
                problem = "Couldn’t restore \(change.role.rawValue.lowercased()). Choose a device in Sound settings."
                break
            }
        }
        refresh()
    }
}
