import AppKit
import Foundation
import IOKit.hid
import VibeKeyCore

/// Writes key bindings to the VibeKey over its vendor interface and waits for each acknowledgement.
/// Runs on the calling thread's run loop; meant for the one-shot `--bind` command.
final class DeviceWriter {
    enum WriteError: Error, CustomStringConvertible {
        case ulanziStudioRunning
        case deviceNotFound
        case sendFailed(IOReturn)
        case noAcknowledgement([UInt8])

        var description: String {
            switch self {
            case .ulanziStudioRunning:
                "Ulanzi Studio is running and would overwrite the binding — quit it first"
            case .deviceNotFound:
                "VibeKey vendor interface not found — plug the device in and quit other apps that seize it"
            case let .sendFailed(code):
                "sending the report failed (IOReturn 0x\(String(UInt32(bitPattern: code), radix: 16))) — replug the device and retry"
            case let .noAcknowledgement(message):
                "device did not acknowledge \(message.map { String(format: "%02x", $0) }.joined(separator: " ")) within \(DeviceWriter.ackTimeout)s — replug and retry"
            }
        }
    }

    static let ackTimeout: CFTimeInterval = 1.0

    private let device: IOHIDDevice
    /// Kept alive: the manager owns the open handle and the run-loop scheduling that delivers replies.
    private let manager: IOHIDManager
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: VendorProtocol.reportLength)
    private var replies: [[UInt8]] = []

    init() throws {
        let running = NSWorkspace.shared.runningApplications.contains {
            $0.executableURL?.lastPathComponent == "UlanziDeck"
        }
        guard !running else { throw WriteError.ulanziStudioRunning }

        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: HIDListener.vendorID,
            kIOHIDProductIDKey: HIDListener.productID,
            kIOHIDPrimaryUsagePageKey: 0xFFFC,
        ] as CFDictionary)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else {
            throw WriteError.deviceNotFound
        }
        self.device = device
        self.manager = manager
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, buffer, VendorProtocol.reportLength, { context, _, _, _, _, report, length in
            let writer = Unmanaged<DeviceWriter>.fromOpaque(context!).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            if let message = VendorProtocol.message(report: bytes) { writer.replies.append(message) }
        }, context)
    }

    deinit { buffer.deallocate() }

    /// Sends the binding plus commit; returns the acknowledgements received.
    func bind(_ control: DeviceControl, to binding: DeviceBinding) throws -> [[UInt8]] {
        try [DeviceMessage.setBinding(control, binding), DeviceMessage.commit].map(send)
    }

    private func send(_ message: [UInt8]) throws -> [UInt8] {
        replies.removeAll()
        let report = VendorProtocol.report(message: message)
        let result = report.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(VendorProtocol.reportID), $0.baseAddress!, report.count)
        }
        guard result == kIOReturnSuccess else { throw WriteError.sendFailed(result) }
        let deadline = Date().addingTimeInterval(Self.ackTimeout)
        while Date() < deadline {
            if let ack = replies.first(where: { DeviceMessage.isAcknowledgement($0, of: message) }) { return ack }
            CFRunLoopRunInMode(.defaultMode, 0.05, true)
        }
        throw WriteError.noAcknowledgement(message)
    }
}
