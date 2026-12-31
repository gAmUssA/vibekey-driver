import Testing
@testable import VibeKeyCore

struct DJIMic2ConnectionTests {
    @Test func pendingChannelIsNotAnOpenChannel() {
        let link = DJIMic2Connection(started: 10)
        #expect(link.phase == .opening)
        #expect(!link.expired(at: 17))
        #expect(link.expired(at: 19))
    }

    @Test func eachStartupPhaseGetsItsOwnDeadline() {
        var link = DJIMic2Connection(started: 0)
        link.opened(at: 7)
        #expect(link.phase == .waitingForData)
        #expect(!link.expired(at: 10))
        #expect(link.expired(at: 16))
        link.receivedData(at: 14)
        #expect(link.phase == .waitingForReports)
        #expect(!link.expired(at: 16))
        link.receivedData(at: 20)
        #expect(link.expired(at: 27))
    }

    @Test func dataBeforeOpenCallbackDoesNotExtendTheWaitForReports() {
        var link = DJIMic2Connection(started: 0)
        link.receivedData(at: 2)
        link.opened(at: 7)
        #expect(link.phase == .waitingForReports)
        #expect(link.expired(at: 15))
    }

    @Test func onlyFreshReportsKeepTheLinkAlive() {
        var link = DJIMic2Connection(started: 1)
        #expect(link.report(at: 2) == true)
        #expect(link.phase == .ready)
        #expect(link.report(at: 5) == true)
        link.opened(at: 6)
        link.receivedData(at: 7)
        #expect(link.phase == .ready)
        #expect(!link.expired(at: 8))
        #expect(link.report(at: 8.01) == false)
        #expect(link.expired(at: 8.01))
    }
}
