import Testing
@testable import VibeKeyCore

struct DJIMic2GateTests {
    @Test func openOnlyAfterTheAudioProfileIsPresentAndIdle() {
        var gate = DJIMic2Gate()
        #expect(gate.next(.absent, at: 1) == .waitForProfile)
        #expect(gate.next(.routed, at: 3) == .restoreAudio)
        #expect(gate.next(.routed, at: 60) == .restoreAudio)
        #expect(gate.next(.busy, at: 61) == .stopAudio)
        #expect(gate.next(.idle, at: 62) == .settle)
        #expect(gate.next(.idle, at: 65.5) == .settle)
        #expect(gate.next(.idle, at: 66.99) == .settle)
        #expect(gate.next(.idle, at: 67) == .open)
    }

    @Test func aRouteChangeOrMissingProfileRestartsTheQuietPeriod() {
        var gate = DJIMic2Gate()
        #expect(gate.next(.idle, at: 1) == .settle)
        #expect(gate.next(.busy, at: 2) == .stopAudio)
        #expect(gate.next(.idle, at: 3) == .settle)
        #expect(gate.next(.absent, at: 4) == .waitForProfile)
        #expect(gate.next(.absent, at: 16) == .reconnect)
        #expect(gate.next(.idle, at: 17) == .settle)
        #expect(gate.next(.routed, at: 18) == .restoreAudio)
        #expect(gate.next(.idle, at: 19) == .settle)
        #expect(gate.next(.idle, at: 22) == .settle)
        #expect(gate.next(.idle, at: 24) == .open)
    }

    @Test func theReportWatchdogPausesAnOpenStreamInsteadOfClosingIt() {
        var link = DJIMic2Connection(started: 0)
        #expect(link.watchdog(at: 8.2) == .openingFailed)
        link.opened(at: 9)
        link.receivedData(at: 9.1)
        #expect(link.watchdog(at: 21) == .none)
        #expect(link.watchdog(at: 21.5) == .pause)
        #expect(link.phase == .paused)
        #expect(link.watchdog(at: 150) == .none)
        #expect(link.report(at: 21) == false)
        #expect(link.report(at: 151) == true)
        #expect(link.phase == .ready)
        #expect(link.watchdog(at: 155) == .pause)
    }

    @Test func anOpenChannelWithoutBytesAlsoStaysInSafeMode() {
        var link = DJIMic2Connection(started: 2)
        link.opened(at: 3)
        #expect(link.watchdog(at: 12) == .pause)
        link.receivedData(at: 13)
        #expect(link.phase == .paused)
        #expect(link.report(at: 14) == true)
        #expect(link.watchdog(at: 15) == .none)
    }
}
