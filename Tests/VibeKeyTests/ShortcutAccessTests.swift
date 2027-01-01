import Foundation
import Testing
@testable import VibeKey
import VibeKeyCore

struct ShortcutAccessTests {
    @Test func onlyNewPadShortcutsNeedPermission() throws {
        let key = try Keystroke(parse: "ctrl+fn")
        let held = Firing(control: "mic", gesture: .tap, action: .holdKeystroke(key))
        let tap = Firing(control: "mic", gesture: .tap, action: .keystroke(key))
        for allowed in [true, false] {
            #expect(ShortcutAccess.allows(held, check: { allowed }) == allowed)
            #expect(ShortcutAccess.allows(tap, check: { allowed }) == allowed)
        }
        var checked = false
        let release = Firing(control: "mic", gesture: .tap, action: held.action, phase: .up)
        let focus = Firing(control: "approve", gesture: .tap, action: .agent(.focus))
        let shell = Firing(control: "dial-click", gesture: .hold, action: .shell("echo test"))
        for firing in [release, focus, shell] {
            let allowed = ShortcutAccess.allows(firing) {
                checked = true
                return false
            }
            #expect(allowed)
        }
        #expect(!checked)
    }

    @Test func settingsNamesFollowTheInstalledSystem() {
        let cases = [
            (14, 0, "Accessibility"),
            (26, 5, "Accessibility"),
            (27, 0, "Device Control and Data Access"),
            (27, 2, "Device Control and Data Access"),
            (27, 3, "System & App Protection Override"),
            (28, 0, "System & App Protection Override")
        ]
        for (major, minor, title) in cases {
            let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1)
            #expect(ShortcutAccess.paneName(on: version) == title)
        }
    }

    @Test func openingShortcutSettingsUsesTheVerifiedDeepLinkOnceAndReportsFailure() {
        for accepted in [true, false] {
            var opened: [String] = []
            let result = SystemSettingsPane.shortcutAccess.open { url in
                opened.append(url.absoluteString)
                return accepted
            }
            #expect(result == accepted)
            #expect(opened == ["x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"])
        }
    }

    @Test func receivingLinkAndSendingKeysHaveDistinctSettings() {
        let destinations: [(SystemSettingsPane, String)] = [
            (.bluetoothPrivacy, "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"),
            (.monitoring, "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
        ]
        for (pane, expected) in destinations {
            var opened: [String] = []
            let accepted = pane.open { url in
                opened.append(url.absoluteString)
                return true
            }
            #expect(accepted)
            #expect(opened == [expected])
        }
    }
}

extension DJIMicControllerTests {
    @Test func practiceOffersSettingsOnlyAfterAVerifiedTestAndOnlyWhileDenied() throws {
        let rig = try Rig()
        rig.trusted = false
        rig.mic.refreshAccess()
        rig.mic.start(rig.input)
        rig.input.ready()
        rig.mic.previewTap()
        #expect(!rig.mic.needsShortcutAccess)
        rig.tap(at: 2)
        #expect(rig.mic.needsShortcutAccess)
        #expect(!rig.mic.enabled)
        rig.trusted = true
        rig.mic.refreshAccess()
        #expect(!rig.mic.needsShortcutAccess)
        #expect(rig.mic.canEnable)
        #expect(!rig.mic.enabled)
        #expect(rig.posted.isEmpty)
    }

    @Test func refreshingARevokedGrantDisarmsPendingTapsUntilExplicitEnable() throws {
        let rig = try Rig()
        rig.testMultiTapProfile()
        rig.mic.enable()
        #expect(rig.mic.shortcutAccess && rig.mic.enabled)
        rig.tap(at: 4)
        #expect(rig.mic.pendingTaps == 1)
        rig.trusted = false
        rig.mic.refreshAccess()
        #expect(!rig.mic.shortcutAccess)
        #expect(!rig.mic.enabled)
        #expect(rig.mic.ready)
        #expect(rig.mic.recoveryPane == .shortcutAccess)
        #expect(rig.mic.pendingTaps == 0)
        rig.trusted = true
        rig.mic.refreshAccess()
        rig.finish(at: 4.85)
        #expect(rig.mic.shortcutAccess)
        #expect(!rig.mic.enabled)
        #expect(rig.posted.isEmpty)
        #expect(rig.mic.canEnable)
        rig.mic.enable()
        rig.tap(at: 6)
        rig.finish(at: 6.85)
        #expect(rig.posted == [try Keystroke(parse: rig.mic.shortcut)])
    }

    @Test func grantedAccessDoesNotEraseBluetoothRecoveryOrBypassPhysicalVerification() throws {
        let rig = try Rig()
        rig.mic.start(rig.input)
        rig.input.fail(.bluetooth)
        rig.mic.refreshAccess()
        #expect(rig.mic.shortcutAccess)
        #expect(rig.mic.recoveryPane == .bluetooth)
        #expect(rig.mic.linkFailed)
        rig.mic.start(rig.input)
        rig.input.ready()
        rig.mic.enable()
        #expect(!rig.mic.enabled)
        #expect(rig.posted.isEmpty)
    }

    @Test func enableChecksPostingAgainEvenWhenTheDisplayedPermissionWasAllowed() throws {
        let rig = try Rig()
        rig.practice()
        rig.mic.refreshAccess()
        #expect(rig.mic.shortcutAccess)
        rig.trusted = false
        rig.mic.enable()
        #expect(!rig.mic.shortcutAccess)
        #expect(!rig.mic.enabled)
        #expect(rig.mic.testCount == 1)
        #expect(rig.mic.recoveryPane == .shortcutAccess)
        #expect(rig.posted.isEmpty)
    }
}
