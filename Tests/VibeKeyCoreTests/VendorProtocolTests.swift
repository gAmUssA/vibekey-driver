import Testing
@testable import VibeKeyCore

/// Reports captured from the device and Ulanzi Studio 3.4.16 on 2026-12-16 (see PROTOCOL.md).
enum CapturedVendor {
    static let setMic = hex("5573eede5d5a84b0c5a3f1257f696037f03890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aa")
    static let setCheckInsert = hex("552212ccfbd6217921df4132af968835df3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aa")
    static let commit = hex("55b586766ed9cb9f3c3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aa")
    /// Device reply to our own "check = F16" write.
    static let ackCheckF16 = hex("554d74925b812d50a4b7c39bb943fb027e3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaad3890c499a360aaadb7eb5a9b0bef18")

    static func hex(_ text: String) -> [UInt8] {
        stride(from: 0, to: text.count, by: 2).map {
            UInt8(text[text.index(text.startIndex, offsetBy: $0)..<text.index(text.startIndex, offsetBy: $0 + 2)], radix: 16)!
        }
    }
}

struct VendorProtocolTests {
    @Test func zeroBlockMatchesCapturedPadding() {
        #expect(VendorProtocol.encrypt(block: [0, 0, 0, 0, 0, 0, 0, 0]) == [0x38, 0x90, 0xC4, 0x99, 0xA3, 0x60, 0xAA, 0xAD])
    }

    @Test func decryptInvertsEncrypt() {
        let block: [UInt8] = [0x8B, 0x10, 0x70, 0x01, 0x01, 0x00, 0x00, 0x00]
        #expect(VendorProtocol.decrypt(block: VendorProtocol.encrypt(block: block)) == block)
    }

    @Test func decodesCapturedButtonEvent() {
        // Check button press, captured while Ulanzi Studio was running.
        #expect(VendorProtocol.decrypt(block: [0x01, 0xAF, 0x8A, 0x95, 0x47, 0x49, 0xFF, 0xFD])
            == [0x8B, 0x10, 0x70, 0x01, 0x01, 0x00, 0x00, 0x00])
    }

    @Test func reproducesUlanziStudioReportsByteForByte() throws {
        #expect(VendorProtocol.report(message: DeviceMessage.setBinding(.mic, try DeviceBinding(parse: "ctrl+option+space")))
            == CapturedVendor.setMic)
        #expect(VendorProtocol.report(message: DeviceMessage.setBinding(.check, DeviceBinding(modifiers: 0, usage: 0x49)))
            == CapturedVendor.setCheckInsert)
        #expect(VendorProtocol.report(message: DeviceMessage.commit) == CapturedVendor.commit)
    }

    @Test func decodesDeviceAcknowledgement() throws {
        let reply = try #require(VendorProtocol.message(report: CapturedVendor.ackCheckF16))
        #expect(reply == [0x81, 0x06, 0x50, 0x14, 0x01, 0x01, 0x01, 0x02, 0x6B])
    }

    @Test func acceptsMatchingAckAndRejectsOthers() throws {
        let request = DeviceMessage.setBinding(.check, try DeviceBinding(parse: "f16"))
        let reply = try #require(VendorProtocol.message(report: CapturedVendor.ackCheckF16))
        #expect(DeviceMessage.isAcknowledgement(reply, of: request))
        let otherSlot = DeviceMessage.setBinding(.cancel, try DeviceBinding(parse: "f16"))
        #expect(!DeviceMessage.isAcknowledgement(reply, of: otherSlot))
        let heartbeat: [UInt8] = [0x06, 0x01, 0x23, 0x00, 0x01]
        #expect(!DeviceMessage.isAcknowledgement(heartbeat, of: request))
        #expect(DeviceMessage.isAcknowledgement([0x81, 0x0B, 0x89, 0x10], of: DeviceMessage.commit))
    }

    @Test func rejectsReportsThatAreNotVendorReports() {
        #expect(VendorProtocol.message(report: Captured.check) == nil)
    }
}

struct DeviceBindingTests {
    @Test func parsesKeysToHIDUsages() throws {
        #expect(try DeviceBinding(parse: "f16") == DeviceBinding(modifiers: 0, usage: 0x6B))
        #expect(try DeviceBinding(parse: "f17") == DeviceBinding(modifiers: 0, usage: 0x6C))
        #expect(try DeviceBinding(parse: "f13") == DeviceBinding(modifiers: 0, usage: 0x68))
        #expect(try DeviceBinding(parse: "return") == DeviceBinding(modifiers: 0, usage: 0x28))
        #expect(try DeviceBinding(parse: "cmd+shift+a") == DeviceBinding(modifiers: 0x0A, usage: 0x04))
    }

    @Test func rejectsUnknownNames() {
        #expect(throws: ConfigError.unknownKey("ctrl+nope")) { try DeviceBinding(parse: "ctrl+nope") }
        #expect(throws: ConfigError.unknownModifier("hyper")) { try DeviceBinding(parse: "hyper+a") }
    }

    @Test func controlNamesMatchSlots() {
        #expect(DeviceControl(name: "check") == .check)
        #expect(DeviceControl(name: "x") == .cancel)
        #expect(DeviceControl(name: "dial-left")?.rawValue == 5)
        #expect(DeviceControl(name: "wheel") == nil)
    }
}
