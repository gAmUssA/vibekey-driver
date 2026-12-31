import Foundation
import VibeKeyCore

/// The first profile edit copies the old global shortcut to each mic before updating it for older builds.
struct DJIMicPreferences {
    let defaults: UserDefaults

    var source: DJIMicSource {
        DJIMicSource(rawValue: defaults.string(forKey: "djiSource") ?? "") ?? .miniUSB
    }

    private func key(_ source: DJIMicSource) -> String { "djiProfiles.v1.\(source.rawValue)" }

    private var original: DJIMicProfiles {
        DJIMicProfiles(shortcut: defaults.string(forKey: "djiShortcut") ?? "")
    }

    func profiles(for source: DJIMicSource) -> DJIMicProfiles {
        guard let data = defaults.data(forKey: key(source)),
              let profiles = try? PropertyListDecoder().decode(DJIMicProfiles.self, from: data) else { return original }
        return profiles
    }

    func save(_ profiles: DJIMicProfiles, for source: DJIMicSource) throws {
        let encoder = PropertyListEncoder()
        let data = try encoder.encode(profiles)
        let initial = try encoder.encode(original)
        for other in DJIMicSource.allCases where other != source && defaults.object(forKey: key(other)) == nil {
            defaults.set(initial, forKey: key(other))
        }
        defaults.set(data, forKey: key(source))
        defaults.set(profiles.current[.single], forKey: "djiShortcut")
    }
}
