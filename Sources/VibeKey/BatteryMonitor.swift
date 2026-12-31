import AppKit
import IOKit.hid
import VibeKeyCore

/// Reads the pad's charge over the vendor interface. Its only outgoing message is `BatteryStatus.request`.
@MainActor
final class BatteryMonitor {
    /// A sleeping pad never answers, so readings are refreshed on key presses instead of on a timer.
    static let refreshInterval: TimeInterval = 300
    /// Spaces out unanswered requests while the dial spins.
    static let retryInterval: TimeInterval = 5

    var onChange: ((BatteryStatus?) -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: VendorProtocol.reportLength)
    private let queue = DispatchQueue(label: "dev.vibekey.battery", qos: .utility)
    private var device: IOHIDDevice?
    private var lastReading: TimeInterval?
    private var lastRequest: TimeInterval?

    func start() {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: HIDListener.vendorID,
            kIOHIDProductIDKey: HIDListener.productID,
            kIOHIDPrimaryUsagePageKey: 0xFFFC
        ] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context!).takeUnretainedValue()
            nonisolated(unsafe) let device = device
            MainActor.assumeIsolated { monitor.attach(device) }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, _ in
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.detach() }
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func attach(_ device: IOHIDDevice) {
        self.device = device
        IOHIDDeviceRegisterInputReportCallback(
            device, buffer, VendorProtocol.reportLength,
            { context, _, _, _, _, report, length in
                let bytes = Array(UnsafeBufferPointer(start: report, count: length))
                let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated { monitor.receive(bytes) }
            }, Unmanaged.passUnretained(self).toOpaque()
        )
        refreshIfStale()
    }

    private func detach() {
        device = nil
        lastReading = nil
        lastRequest = nil
        onChange?(nil)
    }

    private func receive(_ report: [UInt8]) {
        guard let message = VendorProtocol.message(report: report),
              let status = BatteryStatus(message: message) else { return }
        lastReading = ProcessInfo.processInfo.systemUptime
        onChange?(status)
    }

    static func isDue(now: TimeInterval, lastReading: TimeInterval?, lastRequest: TimeInterval?) -> Bool {
        if let lastReading, now - lastReading < refreshInterval { return false }
        if let lastRequest, now - lastRequest < retryInterval { return false }
        return true
    }

    /// Called on connection, a press, or an explicit retry. Never poll a sleeping pad.
    @discardableResult
    func refreshIfStale() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        guard let device, Self.isDue(now: now, lastReading: lastReading, lastRequest: lastRequest) else {
            return false
        }
        lastRequest = now
        nonisolated(unsafe) let target = device
        // Off the main thread: a stalled USB transfer must not freeze the menu.
        queue.async {
            let report = VendorProtocol.report(message: BatteryStatus.request)
            IOHIDDeviceSetReport(target, kIOHIDReportTypeOutput, CFIndex(VendorProtocol.reportID), report, report.count)
        }
        return true
    }
}
