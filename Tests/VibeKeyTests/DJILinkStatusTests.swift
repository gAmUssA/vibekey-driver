import Testing
@testable import VibeKey
@testable import VibeKeyCore

extension DJIMicControllerTests {
    @Test func typedShortcutStartsWithTheSavedKeyAndClearsOnlyByChoice() {
        var entry = DJIShortcutDraft(.double, saved: "cmd+z")
        #expect(entry.text == "cmd+z")
        #expect(entry.preview == "cmd+z")
        #expect(!entry.canSave)
        entry.text = "Cmd + Z"
        #expect(!entry.canSave)
        entry.text = "f19"
        #expect(entry.preview == "f19")
        #expect(entry.canSave)
        entry.text = ""
        #expect(entry.preview == nil)
        #expect(entry.canSave)
        #expect(!DJIShortcutDraft(.double, saved: "").canSave)
    }

    @Test func invalidTextAndAnEmptyPrimaryCanNeverBeSaved() {
        var entry = DJIShortcutDraft(.single, saved: "f20")
        for draft in ["", "x", "ctrl++space", "enter"] {
            entry.text = draft
            #expect(entry.preview == nil)
            #expect(!entry.canSave)
        }
        entry.reset()
        #expect(entry.canSave)
        #expect(entry.preview == "ctrl+option+space")
        var send = DJIShortcutDraft(.send, saved: "cmd+return")
        send.reset()
        #expect(send.preview == "return")
        #expect(send.canSave)
    }

    @Test func deviceDetectionAloneNeverVerifiesTheLinkButton() throws {
        let rig = try Rig()
        let connected = DJIMicStatus(access: .allowed, devices: 1)
        let mic = rig.mic
        mic.select(.mic2Bluetooth)
        #expect(connected.linkStatus(for: mic) == .detected)
        mic.start(rig.input)
        #expect(connected.linkStatus(for: mic) == .connecting)
        rig.input.ready()
        #expect(connected.linkStatus(for: mic) == .listening)
        mic.previewTap()
        #expect(connected.linkStatus(for: mic) == .listening)
        rig.tap(at: 2)
        #expect(connected.linkStatus(for: mic) == .verified)
        rig.input.fail(.bluetooth)
        #expect(connected.linkStatus(for: mic) == .failed)
        #expect(mic.recoveryPane == .bluetooth)
        #expect(!mic.canEnable)
        mic.start(rig.input)
        #expect(mic.recoveryPane == nil)
        #expect(connected.linkStatus(for: mic) == .connecting)
    }

    @Test func offlineStatesGiveDifferentSetupAdvice() throws {
        let rig = try Rig()
        let mic = rig.mic
        #expect(DJIMicStatus().linkStatus(for: mic) == .needsAccess)
        #expect(DJIMicStatus(access: .denied).linkStatus(for: mic) == .needsAccess)
        #expect(DJIMicStatus(access: .allowed, devices: 0).linkStatus(for: mic) == .absent)
        #expect(DJIMicStatus(access: .allowed, devices: 2).linkStatus(for: mic) == .multiple)
        mic.select(.mic2Bluetooth)
        #expect(DJIMicStatus(access: .allowed, devices: 1, headset: true).linkStatus(for: mic) == .audioInUse)
    }

    @Test func failedTestOffersRecoveryOnlyForTheCurrentDevice() throws {
        let rig = try Rig()
        rig.mic.select(.mic2Bluetooth)
        rig.mic.start(rig.input)
        rig.input.fail(.sound)
        #expect(rig.mic.linkFailed)
        #expect(rig.mic.recoveryPane == .sound)
        rig.mic.select(.miniUSB)
        #expect(!rig.mic.linkFailed)
        #expect(rig.mic.recoveryPane == nil)
        rig.mic.start(rig.input)
        rig.input.fail(.monitoring)
        #expect(rig.mic.recoveryPane == .monitoring)
        #expect(rig.posted.isEmpty)
    }

    @Test func postAccessFailureKeepsThePhysicalTestValid() throws {
        let rig = try Rig()
        rig.trusted = false
        rig.practice()
        rig.mic.enable()
        #expect(rig.mic.recoveryPane == .shortcutAccess)
        #expect(!rig.mic.linkFailed)
        #expect(rig.mic.canEnable)
        rig.mic.refreshAccess()
        #expect(rig.mic.message != nil)
        rig.trusted = true
        rig.mic.refreshAccess()
        #expect(rig.mic.message == nil)
        #expect(rig.mic.recoveryPane == nil)
        #expect(!rig.mic.enabled)
        #expect(rig.mic.canEnable)
        rig.mic.enable()
        #expect(rig.mic.enabled)
        #expect(rig.mic.recoveryPane == nil)
    }

    @Test func deniedShortcutNamesThePaneMacOSOpens() throws {
        let rig = try Rig()
        rig.trusted = false
        rig.practice()
        rig.mic.enable()
        let message = try #require(rig.mic.message)
        if #available(macOS 27.3, *) {
            #expect(message.contains("System & App Protection Override"))
        } else if #available(macOS 27, *) {
            #expect(message.contains("Device Control"))
        } else {
            #expect(message.contains("Accessibility"))
        }
        #expect(rig.mic.recoveryPane?.title == "Open Settings…")
        #expect(rig.posted.isEmpty)
        #expect(rig.mic.sentCount == 0)
    }
}
