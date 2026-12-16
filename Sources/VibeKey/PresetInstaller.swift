import Foundation
import VibeKeyCore

/// Writes a preset to the device, then to config.json. Blocking: call off the main thread or from the CLI.
enum PresetInstaller {
    static func install(_ preset: Preset, progress: (String) -> Void) throws {
        let writer = try DeviceWriter()
        for control in DeviceControl.allCases {
            guard let text = preset.bindings[control] else { continue }
            _ = try writer.bind(control, to: DeviceBinding(parse: text))
            progress("\(control.title) → \(KeyLabel.symbols(text))")
        }
        let current = try Data(contentsOf: configURL)
        let backup = configURL.appendingPathExtension("bak")
        try? FileManager.default.removeItem(at: backup)
        try FileManager.default.copyItem(at: configURL, to: backup)
        try ConfigEditor.apply(preset, to: current).write(to: configURL, options: .atomic)
        progress("config.json updated (previous version: config.json.bak)")
    }
}
