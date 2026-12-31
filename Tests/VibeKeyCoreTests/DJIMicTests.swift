import Testing
@testable import VibeKeyCore

struct DJIMicTests {
    @Test func onlyMatchTheSelectedReceiverFamily() {
        #expect(DJIMicSource.vendorID == 0x2CA3)
        #expect(DJIMicSource.miniUSB.productIDs == [0x4011])
        #expect(DJIMicSource.mic3USB.productIDs == [0x4015, 0x4115])
        #expect(DJIMicSource.mic2Bluetooth.productIDs.isEmpty)
        #expect(DJIMicSource.consumerPage == 0x0C)
        #expect(DJIMicSource.consumerControl == 1)
    }

    // Published Mic Mini HID element values and 1 ms release interval, linked in PROTOCOL.md.
    @Test func receiverReportsOneShortTapOnRelease() {
        var button = DJIReceiverButton()
        #expect(button.receive(page: 0x0C, usage: 0xE9, value: 1, at: 5) == nil)
        let tap = button.receive(page: 0x0C, usage: 0xE9, value: 0, at: 5.001)
        #expect(tap == DJITap(began: 5, ended: 5.001))
        #expect(button.receive(page: 0x0C, usage: 0xE9, value: 0, at: 5.002) == nil)
    }

    @Test func repeatedAndOverlappingVolumeUsagesAreOneButton() {
        var button = DJIReceiverButton()
        #expect(button.receive(page: 12, usage: 0xEA, value: 1, at: 1) == nil)
        #expect(button.receive(page: 12, usage: 0xEA, value: 1, at: 1.1) == nil)
        #expect(button.receive(page: 12, usage: 0xE9, value: 1, at: 1.2) == nil)
        #expect(button.receive(page: 12, usage: 0xEA, value: 0, at: 1.3) == nil)
        #expect(button.receive(page: 12, usage: 0xE9, value: 0, at: 1.4) == DJITap(began: 1, ended: 1.4))
    }

    @Test func wrongPageOtherUsagesAndHoldsAreSilent() {
        var button = DJIReceiverButton()
        for value in [1, 0] {
            #expect(button.receive(page: 7, usage: 0xE9, value: value, at: 1) == nil)
            #expect(button.receive(page: 12, usage: 0xE2, value: value, at: 1) == nil)
        }
        #expect(button.receive(page: 12, usage: 0xE9, value: 1, at: 2) == nil)
        #expect(button.receive(page: 12, usage: 0xE9, value: 0, at: 3) == nil)
    }

    @Test func rejectsExactHoldAndStaleBoundariesAndAcceptsAnExactlySpacedTap() {
        var button = DJIReceiverButton()
        #expect(button.receive(page: 12, usage: 0xE9, value: 1, at: 10) == nil)
        #expect(button.receive(page: 12, usage: 0xE9, value: 0, at: 10.7) == nil)
        var session = DJIMicSession(connectedAt: 1)
        #expect(session.receive(DJITap(began: 3, ended: 3), now: 3) == .tested)
        #expect(session.receive(DJITap(began: 3.4, ended: 3.4), now: 3.4) == .tested)
        #expect(session.receive(DJITap(began: 8, ended: 8), now: 8.2) == nil)
    }

    @Test func invalidInputCancelsAndTheNextFreshPressStillWorks() {
        for (time, value) in [(0.0, 1), (0.9, 0), (1.1, 2), (.nan, 1)] {
            var button = DJIReceiverButton()
            #expect(button.receive(page: 12, usage: 0xEA, value: 1, at: 1) == nil)
            #expect(button.receive(page: 12, usage: 0xEA, value: value, at: time) == nil)
            #expect(button.receive(page: 12, usage: 0xEA, value: 0, at: 1.2) == nil)
            #expect(button.receive(page: 12, usage: 0xEA, value: 1, at: 2) == nil)
            #expect(button.receive(page: 12, usage: 0xEA, value: 0, at: 2.1) != nil)
        }
    }

    @Test func everyConnectionRequiresAPracticeTapAndExplicitEnable() {
        var session = DJIMicSession(connectedAt: 1)
        session.enable(at: 1.1)
        #expect(!session.isEnabled)
        #expect(session.receive(DJITap(began: 2, ended: 2.05), now: 2.06) == .tested)
        #expect(session.testCount == 1)
        session.enable(at: 2.5)
        #expect(session.isEnabled)
        #expect(session.receive(DJITap(began: 3, ended: 3.05), now: 3.06) == .sendShortcut)
        #expect(session.receive(DJITap(began: 3.1, ended: 3.2), now: 3.21) == nil)
        session = DJIMicSession(connectedAt: 4)
        #expect(session.testCount == 0)
        #expect(session.receive(DJITap(began: 5, ended: 5.1), now: 5.11) == .tested)
    }

    @Test func queuedPressMustNotCrossAnEnableOrReconnectBoundary() {
        var session = DJIMicSession(connectedAt: 1)
        #expect(session.receive(DJITap(began: 0.9, ended: 1.05), now: 1.06) == nil)
        #expect(session.receive(DJITap(began: 1.1, ended: 1.2), now: 2) == nil)
        #expect(session.receive(DJITap(began: 1.1, ended: 1.2), now: 1.1) == nil)
        #expect(session.receive(DJITap(began: 2, ended: 2.1), now: 2.1) == .tested)
        session.enable(at: 3)
        #expect(session.receive(DJITap(began: 2.9, ended: 3.05), now: 3.06) == nil)
        #expect(session.receive(DJITap(began: 4, ended: 4.1), now: 5) == nil)
        #expect(session.receive(DJITap(began: 6, ended: 6.1), now: 6.1) == .sendShortcut)
    }
}
