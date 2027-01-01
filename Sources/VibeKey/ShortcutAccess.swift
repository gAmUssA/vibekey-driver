import AppKit
import CoreGraphics
import VibeKeyCore

/// Global CGEvent posting and per-app accessibility trust are separate decisions on macOS.
enum ShortcutAccess {
    static func canPost() -> Bool { CGPreflightPostEventAccess() }

    /// Always attempt the matching key-up, even if access changed during a held press.
    static func allows(_ firing: Firing, check: () -> Bool = canPost) -> Bool {
        switch firing.action {
        case .keystroke: check()
        case .holdKeystroke: firing.phase == .up || check()
        case .agent, .shell: true
        }
    }

    static var paneName: String { paneName(on: ProcessInfo.processInfo.operatingSystemVersion) }

    static func paneName(on version: OperatingSystemVersion) -> String {
        switch (version.majorVersion, version.minorVersion) {
        case (..<27, _): "Accessibility"
        case (27, ..<3): "Device Control and Data Access"
        default: "System & App Protection Override"
        }
    }

    static var guidance: String {
        "To send shortcuts, select VibeKey in Privacy & Security → \(paneName)."
    }

    static let staleEntryHelp = "Use + to add VibeKey. If an older copy is listed, remove that entry first."
}

/// Settings opens the same anchor under different pane names across macOS versions.
enum SystemSettingsPane: String {
    case sound = "com.apple.Sound-Settings.extension"
    case bluetooth = "com.apple.BluetoothSettings"
    case bluetoothPrivacy = "com.apple.preference.security?Privacy_Bluetooth"
    case monitoring = "com.apple.preference.security?Privacy_ListenEvent"
    case shortcutAccess = "com.apple.preference.security?Privacy_Accessibility"

    var title: String {
        switch self {
        case .sound: "Sound Settings…"
        case .bluetooth: "Bluetooth Settings…"
        case .bluetoothPrivacy: "Bluetooth Access…"
        case .monitoring: "Input Monitoring…"
        case .shortcutAccess: "Open Settings…"
        }
    }

    @MainActor
    func open() {
        if open(using: { NSWorkspace.shared.open($0) }) { return }
        let alert = NSAlert()
        alert.messageText = "Couldn’t open System Settings"
        alert.informativeText = self == .shortcutAccess ? ShortcutAccess.guidance : "Open \(title.dropLast()) manually."
        alert.runModal()
    }

    func open(using openURL: (URL) -> Bool) -> Bool {
        guard let url = URL(string: "x-apple.systempreferences:" + rawValue) else { return false }
        return openURL(url)
    }
}
