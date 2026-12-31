import AppKit
import ServiceManagement

/// Launch at login, owned by macOS (System Settings → General → Login Items).
enum LoginItem {
    static var menuState: NSControl.StateValue { menuState(for: SMAppService.mainApp.status) }

    static func menuState(for status: SMAppService.Status) -> NSControl.StateValue {
        switch status {
        case .enabled: .on
        // Registered, but the user has to allow it in System Settings.
        case .requiresApproval: .mixed
        default: .off
        }
    }

    /// Flips the setting. Returns a line for the menu when the user must act, nil when it just worked.
    static func toggle() throws -> String? {
        let service = SMAppService.mainApp
        switch service.status {
        case .enabled:
            try service.unregister()
        case .requiresApproval:
            SMAppService.openSystemSettingsLoginItems()
            return "Allow VibeKey under Login Items"
        default:
            try service.register()
            if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
                return "Allow VibeKey under Login Items"
            }
        }
        return nil
    }
}
