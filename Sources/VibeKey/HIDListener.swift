import Foundation
import IOKit.hid

/// Listen-only reader for the VibeKey keyboard interface. Never seizes the device and never sends to it,
/// so the mic chord keeps reaching other apps unchanged.
final class HIDListener {
    static let vendorID = 0xFFF1
    static let productID = 0x00DD
    static let keyboardUsagePage = 0x0C

    var onReport: (([UInt8]) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    /// Returns false when macOS refuses access (Input Monitoring not granted).
    func start() -> Bool {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: Self.vendorID,
            kIOHIDProductIDKey: Self.productID,
            kIOHIDPrimaryUsagePageKey: Self.keyboardUsagePage,
        ] as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            let listener = Unmanaged<HIDListener>.fromOpaque(context!).takeUnretainedValue()
            IOHIDDeviceRegisterInputReportCallback(device, listener.buffer, 64, { context, _, _, _, _, report, length in
                let listener = Unmanaged<HIDListener>.fromOpaque(context!).takeUnretainedValue()
                listener.onReport?(Array(UnsafeBufferPointer(start: report, count: length)))
            }, context)
            listener.onConnectionChange?(true)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, _ in
            Unmanaged<HIDListener>.fromOpaque(context!).takeUnretainedValue().onConnectionChange?(false)
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        return IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess
    }

    deinit { buffer.deallocate() }
}
