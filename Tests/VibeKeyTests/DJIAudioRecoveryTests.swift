import Testing
@testable import VibeKey
@testable import VibeKeyCore

extension DJIMicControllerTests {
    @Test func audioPreflightDoesNotCloseTheInputOrAuthorizeKeys() throws {
        let rig = try Rig()
        rig.mic.select(.mic2Bluetooth)
        rig.mic.start(rig.input)
        rig.input.pause()
        #expect(rig.mic.paused)
        #expect(rig.mic.listening)
        #expect(!rig.input.stopped)
        #expect(rig.mic.recoveryPane == .sound)
        rig.tap(at: 4)
        #expect(!rig.mic.canEnable)
        #expect(rig.mic.testCount == 0)
        rig.input.progress("Waiting for audio to settle")
        #expect(!rig.mic.paused)
        rig.input.ready()
        rig.tap(at: 5)
        #expect(rig.mic.canEnable)
        #expect(rig.posted.isEmpty)
    }

    @Test func pausedStreamsCancelUnfinishedGesturesAndRequireANewTest() throws {
        for mode in [DJIMicMode.multiTap, .timedSelector] {
            let rig = try Rig()
            rig.input.connectionID = "active"
            rig.mic.select(.mic2Bluetooth)
            if mode == .multiTap { rig.testMultiTapProfile() } else { rig.testSelector() }
            rig.tap(at: 4)
            #expect(rig.mic.gesture.pending)
            rig.input.pause()
            #expect(rig.mic.paused)
            #expect(!rig.mic.gesture.pending)
            #expect(!rig.mic.enabled)
            #expect(!rig.input.stopped)
            rig.finish(at: 4.9)
            rig.input.ready()
            rig.mic.enable()
            #expect(!rig.mic.paused)
            #expect(!rig.mic.enabled)
            #expect(!rig.mic.canEnable)
            #expect(!rig.mic.reusingTest)
            #expect(rig.posted.isEmpty)
            rig.input.disconnect()
            #expect(rig.input.stopped)
        }
    }
}

@MainActor
struct DJIAudioRecoveryTests {
    private final class System: DJIAudioSystem {
        let mic = DJIAudioDevice(id: 2, uid: "tx", name: "DJI-MIC2-ABCD")
        let speakers = DJIAudioDevice(id: 3, uid: "spk", name: "Speakers")
        let input = DJIAudioDevice(id: 4, uid: "in", name: "AU05")
        let alerts = DJIAudioDevice(id: 5, uid: "alerts", name: "Headphones")
        var missing: DJIAudioDevice?
        var failed: DJIAudioRoute?
        var changed: [DJIAudioRoute] = []
        var changeDuringWrite = false
        lazy var defaults: [DJIAudioRoute: DJIAudioDevice] = [
            .output: speakers, .input: input, .alerts: alerts
        ]
        func current(_ role: DJIAudioRoute) -> DJIAudioDevice? { defaults[role] }
        func available(_ device: DJIAudioDevice, for role: DJIAudioRoute) -> Bool { device != missing }
        func select(_ device: DJIAudioDevice, for role: DJIAudioRoute) -> Bool {
            changed.append(role)
            if failed == role { return false }
            defaults[role] = device
            if changeDuringWrite { defaults[.input] = speakers }
            return true
        }
        func connectMic() { for role in DJIAudioRoute.allCases { defaults[role] = mic } }
    }

    @Test func observingALinkNeverWritesAndRestoreHonorsSeparateAlerts() throws {
        let system = System()
        let audio = DJIMicAudio(system: system)
        audio.refresh()
        system.connectMic()
        audio.refresh()
        let offer = try #require(audio.offer)
        #expect(offer.count == 3)
        #expect(DJIAudioRecoveryView.rows(offer).map(\.label) == ["Input", "Output", "Alerts"])
        #expect(system.changed.isEmpty)
        audio.restore(offer)
        #expect(system.defaults == [.input: system.input, .output: system.speakers, .alerts: system.alerts])
        #expect(audio.offer == nil)
        #expect(!audio.routed)
    }

    @Test func sharedSpeakersGetOneLabelButRestoreBothSystemRoles() throws {
        let system = System()
        system.defaults[.alerts] = system.speakers
        let audio = DJIMicAudio(system: system)
        audio.refresh()
        system.connectMic()
        audio.refresh()
        let offer = try #require(audio.offer)
        let rows = DJIAudioRecoveryView.rows(offer)
        #expect(rows.map(\.label) == ["Input", "Output and alerts"])
        #expect(rows.map(\.name) == ["AU05", "Speakers"])
        audio.restore(offer)
        #expect(Set(system.changed) == [.output, .input, .alerts])
    }

    @Test func cannotGuessMissingDevicesOrOverwriteNewChoices() throws {
        let system = System()
        system.connectMic()
        let audio = DJIMicAudio(system: system)
        audio.refresh()
        #expect(audio.routed)
        #expect(audio.offer == nil)
        system.defaults = [.input: system.input, .output: system.speakers, .alerts: system.alerts]
        audio.refresh()
        system.connectMic()
        audio.refresh()
        let old = try #require(audio.offer)
        system.missing = system.alerts
        audio.restore(old)
        #expect(audio.offer == nil)
        #expect(system.changed.isEmpty)
        system.missing = nil
        system.defaults[.alerts] = system.speakers
        audio.restore(old)
        #expect(system.changed.isEmpty)
        let new = try #require(audio.offer)
        #expect(new.count == 2)
        system.changeDuringWrite = true
        audio.restore(new)
        #expect(system.changed == [.output])
        #expect(system.defaults[.input] == system.speakers)
        #expect(system.defaults[.alerts] == system.speakers)
    }

    @Test func failedOrStaleRestoreLeavesARecoveryPath() throws {
        let system = System()
        let audio = DJIMicAudio(system: system)
        audio.refresh()
        system.defaults[.input] = system.mic
        audio.refresh()
        let offer = try #require(audio.offer)
        #expect(offer.map(\.role) == [.input])
        system.failed = .input
        audio.restore(offer)
        #expect(audio.problem != nil)
        #expect(audio.routed)
        system.failed = nil
        system.defaults[.input] = system.input
        audio.refresh()
        #expect(audio.problem == nil)
        #expect(audio.offer == nil)
        audio.restore(offer)
        #expect(system.changed == [.input])
    }

    @Test func neverCombinesTwoTransmittersInOneRestore() {
        let system = System()
        let audio = DJIMicAudio(system: system)
        audio.refresh()
        system.connectMic()
        system.defaults[.alerts] = DJIAudioDevice(id: 7, uid: "other", name: "DJI-MIC2-CDEF")
        audio.refresh()
        #expect(audio.routed)
        #expect(audio.offer == nil)
        #expect(system.changed.isEmpty)
    }
}
