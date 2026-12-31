import Testing
@testable import VibeKeyCore

struct BatteryTests {
    // Decrypted messages captured from the pad on 2026-12-15 and 2026-12-31.
    static let reply: [UInt8] = [0x81, 0x01, 0x02, 0x11, 0x76, 0x0F, 0x50, 0x00, 0x3F, 0x02]
    static let notice: [UInt8] = [0x0B, 0x7B, 0x77, 0x0F, 0x00, 0x50, 0x43, 0x02]
    static let earlierNotice: [UInt8] = [0x0B, 0x7B, 0xBD, 0x0F, 0x00, 0x5A, 0x04, 0x02]

    @Test func readsCapturedReplyAndNotices() {
        #expect(BatteryStatus(message: Self.reply) == BatteryStatus(percent: 80, charging: false))
        #expect(BatteryStatus(message: Self.notice) == BatteryStatus(percent: 80, charging: false))
        #expect(BatteryStatus(message: Self.earlierNotice) == BatteryStatus(percent: 90, charging: false))
    }

    @Test(arguments: [
        [0x81, 0x01, 0x42, 0x11, 0x10, 0x0E], // sleep timer reply
        [0x06, 0x03, 0x0A, 0x11, 0x01], // pad awake
        [0x8B, 0x0B, 0x01, 0xFF, 0xFF],
        [0x01, 0x01, 0x02, 0x01], // our own request
        [],
    ] as [[UInt8]])
    func ignoresOtherMessages(message: [UInt8]) {
        #expect(BatteryStatus(message: message) == nil)
    }

    @Test func rejectsReadingsThatAreNotReady() {
        var unknownVoltage = Self.reply
        unknownVoltage[4] = 0xFF
        unknownVoltage[5] = 0xFF
        #expect(BatteryStatus(message: unknownVoltage) == nil)
        var impossible = Self.notice
        impossible[5] = 101
        #expect(BatteryStatus(message: impossible) == nil)
        #expect(BatteryStatus(message: [0x81, 0x01, 0x02, 0x11]) == nil)
    }

    /// Charging flags follow the vendor SDK's parser; no charging capture exists yet.
    @Test func readsChargingFlags() {
        #expect(BatteryStatus(message: Self.reply + [0x01])?.charging == true)
        var notice = Self.notice
        notice[4] = 0x08
        #expect(BatteryStatus(message: notice)?.text == "80%, charging")
    }

    @Test func requestIsAReadNotAWrite() {
        #expect(BatteryStatus.request == [0x01, 0x01, 0x02, 0x01])
    }
}
