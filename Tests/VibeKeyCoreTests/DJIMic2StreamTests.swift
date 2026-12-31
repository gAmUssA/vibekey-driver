import Foundation
import Testing
@testable import VibeKeyCore

struct DJIMic2StreamTests {
    @Test func onlyMic2AndAnUnambiguousAdvertisedSerialPortQualify() {
        for name in ["DJI-MIC2-A1BC23", "dji mic 2", "DJI-MIC2-00FA"] {
            #expect(DJIMic2Stream.matches(name: name))
        }
        for name in ["DJI-MICX-00FA", "DJI Mic Mini 2", "DJI Mic 3 TX-000000", "DJI Mic 20", "DJI-MIC2-Headset"] {
            #expect(!DJIMic2Stream.matches(name: name))
        }
        #expect(DJIMic2Stream.channel(standardPorts: [10]) == 10)
        for ports: [UInt8?] in [[], [nil], [12], [10, nil], [10, 10], [11, 10]] {
            #expect(DJIMic2Stream.channel(standardPorts: ports) == nil)
        }
    }

    // Mic Control's published DUML v2 wire sample exercises the checksums only.
    private let frame: [UInt8] = [
        0x55, 0x16, 0x04, 0xFC, 0x02, 0x5A, 0x40, 0xB6, 0x40, 0x5B, 0x01,
        0x02, 0xFF, 0xFF, 0x00, 0x00, 0x37, 0x00, 0x01, 0x00, 0xDD, 0xE2
    ]

    @Test func validatesBothDJIChecksumsAndLength() {
        #expect(DJIMic2Stream.validFrame(frame))
        for index in frame.indices {
            var corrupted = frame
            corrupted[index] ^= 1
            #expect(!DJIMic2Stream.validFrame(corrupted))
        }
        #expect(!DJIMic2Stream.validFrame(Array(frame.dropLast())))
        #expect(!DJIMic2Stream.validFrame([]))
    }

    @Test func oldReceiverAcknowledgementUsesADifferentChecksum() {
        // Published Mic Control v1 ACK, with a valid header but a different CRC-16 convention.
        let acknowledgement: [UInt8] = [
            0x55, 0x0E, 0x04, 0x66, 0x5A, 0x02, 0x01, 0x00, 0x80, 0x5B, 0x01, 0x00, 0xC0, 0xE8
        ]
        #expect(!DJIMic2Stream.validFrame(acknowledgement))
    }

    @Test func unrelatedReportsNeverQualifyAsLinkEvents() {
        // Mic 2 idle, noise cancellation and recording sideband captures from motaiyun/DjiMic.
        let reports: [[UInt8]] = [
            [0x55, 0x16, 5, 0x23, 0x19, 0, 0, 1, 0x77, 0xAB, 0x0A, 9, 0, 3, 12, 0, 0xC0, 27, 31, 2, 5, 4],
            [0x55, 0x16, 5, 0x04, 0x19, 0, 0, 1, 0x77, 0xCC, 0x0A, 0x89, 0, 3, 12, 0, 0xC0, 27, 31, 2, 5, 4],
            [0x55, 0x16, 5, 0x36, 0x19, 0, 0, 1, 0x77, 0x1E, 0x2A, 9, 0, 3, 12, 0, 0xC0, 27, 31, 2, 5, 4]
        ]
        var stream = DJIMic2Stream()
        var sideband = Mic2Sideband()
        for (index, report) in reports.enumerated() {
            #expect(!DJIMic2Stream.validFrame(report))
            #expect(stream.receive(Data(report), at: 0).isEmpty)
            let time = Double(index) / 4
            #expect(feed(report, into: &sideband, start: UInt8(index * 22), at: time).isEmpty)
            #expect(sideband.lastReport == time)
        }
        #expect(stream.lastReport == nil)
    }

    // One physical Link tap on a Pocket 3 combo transmitter. No voice bytes or identifiers.
    private let released: [UInt8] = [
        0x55, 0x16, 0x05, 0x28, 0x19, 0x00, 0x00, 0x01, 0x77, 0x20, 0x0A,
        0x09, 0x00, 0x04, 0x0C, 0x00, 0xB4, 0x0C, 0x0D, 0x01, 0x02, 0x04
    ]
    private let pressed: [UInt8] = [
        0x55, 0x16, 0x05, 0x37, 0x19, 0x00, 0x00, 0x01, 0x77, 0xEE, 0x0A,
        0x09, 0x01, 0x04, 0x0C, 0x00, 0xB4, 0x0C, 0x0D, 0x01, 0x02, 0x04
    ]

    private func feed(_ bytes: [UInt8], into sideband: inout Mic2Sideband,
                      start: UInt8 = 0, at time: TimeInterval) -> [DJITap] {
        bytes.enumerated().compactMap { index, value in
            sideband.receive(value, sequence: start &+ UInt8(index), began: time, at: time)
        }
    }

    @Test func capturedStatusPulsesOnceAcrossSequenceWrap() {
        var status = Mic2Sideband()
        #expect(feed(released, into: &status, start: 230, at: 1).isEmpty)
        #expect(feed(pressed, into: &status, start: 252, at: 1.25) == [DJITap(began: 1.25, ended: 1.25)])
        #expect(feed(pressed, into: &status, start: 18, at: 1.5).isEmpty)
        #expect(feed(released, into: &status, start: 40, at: 1.75).isEmpty)
        #expect(feed(pressed, into: &status, start: 62, at: 2).count == 1)
        #expect(status.lastReport == 2)
    }

    @Test func capturedLinkPulsesReachTheMultiTapProfile() {
        var status = Mic2Sideband()
        var sequence: UInt8 = 0
        var session = DJIMicSession(connectedAt: 0, multipleTaps: true)
        var burst = DJITapSequence()
        var actions: [DJITapGesture] = []
        for (index, report) in [released, pressed, released, pressed, released, pressed, released].enumerated() {
            let time = 1 + Double(index) / 4
            for tap in feed(report, into: &status, start: sequence, at: time) {
                guard session.receive(tap, now: time) == .tested else { continue }
                if let gesture = burst.tap(at: tap.ended) { actions.append(gesture) }
            }
            sequence &+= UInt8(report.count)
        }
        #expect(actions == [.triple])
        #expect(session.testCount == 3)
        #expect(!session.isEnabled)
    }

    @Test func initialHeldButtonAndMissingBlocksNeedANewBaseline() {
        var status = Mic2Sideband()
        #expect(feed(pressed, into: &status, at: 0).isEmpty)
        #expect(feed(released, into: &status, start: 22, at: 0.25).isEmpty)
        #expect(feed(pressed, into: &status, start: 45, at: 0.5).isEmpty)
        #expect(feed(released, into: &status, start: 67, at: 1).isEmpty)
        #expect(feed(pressed, into: &status, start: 89, at: 5).isEmpty)
    }

    @Test func invalidStatusCannotActOrSupplyABaseline() {
        for index in released.indices where index != 3 {
            var status = Mic2Sideband()
            var damaged = released
            damaged[index] ^= 1
            #expect(feed(damaged, into: &status, at: 1).isEmpty)
            #expect(status.lastReport == nil)
            #expect(feed(pressed, into: &status, start: 22, at: 1.25).isEmpty)
        }
    }

    @Test func splitStatusPreservesStartTimeAndRejectsStaleFragments() {
        for end in [1.35, 2] {
            var status = Mic2Sideband()
            #expect(feed(released, into: &status, at: 1).isEmpty)
            #expect(feed(Array(pressed.prefix(10)), into: &status, start: 22, at: 1.25).isEmpty)
            let taps = feed(Array(pressed.dropFirst(10)), into: &status, start: 32, at: end)
            #expect(taps == (end == 2 ? [] : [DJITap(began: 1.25, ended: end)]))
        }
    }

    @Test func linkRequiresBaselineAndForwardSequenceIncludingWrap() {
        var link = Mic2Link()
        #expect(link.observe(sequence: 65534, flags: 0x08, at: 0) == false)
        #expect(link.observe(sequence: 65535, flags: 0, at: 0.5) == false)
        #expect(link.observe(sequence: 0, flags: 0x08, at: 1) == true)
        #expect(link.observe(sequence: 0, flags: 0, at: 1.1) == false)
        #expect(link.observe(sequence: 65535, flags: 0, at: 1.2) == false)
        #expect(link.lastReport == 1)
        #expect(link.observe(sequence: 1, flags: 0x08, at: 1.5) == false)
        #expect(link.observe(sequence: 2, flags: 0, at: 2) == false)
        #expect(link.observe(sequence: 3, flags: 0x08, at: 2.5) == true)
    }

    @Test func gapsAndClockReversalRequireANewBaseline() {
        var link = Mic2Link()
        #expect(link.observe(sequence: 1, flags: 0, at: 1) == false)
        #expect(link.observe(sequence: 2, flags: 0x08, at: 5) == false)
        #expect(link.observe(sequence: 3, flags: 0, at: 5.5) == false)
        #expect(link.observe(sequence: 4, flags: 0x08, at: 4) == false)
        #expect(link.observe(sequence: 5, flags: 0, at: 5) == false)
        #expect(link.observe(sequence: 6, flags: 0x08, at: 6) == true)
    }
}
