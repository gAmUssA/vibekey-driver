import CoreAudio
import Foundation
import IOKit.hid
import VibeKeyCore

/// One selected receiver's Consumer Control collection. Leave keyboards and USB audio alone.
@MainActor
final class DJIUSBListener: DJIMicInput {
    private let source: DJIMicSource
    private var device: IOHIDDevice?
    private var button = DJIReceiverButton()
    private var receive: ((DJIMicEvent) -> Void)?

    // Only reuse a test for this exact attachment. A replacement may have the same product ID.
    var connectionID: String? {
        guard let device else { return nil }
        var entry: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &entry) == KERN_SUCCESS,
              entry != 0 else { return nil }
        return String(entry)
    }

    init(source: DJIMicSource) {
        self.source = source
    }

    func start(_ receive: @escaping (DJIMicEvent) -> Void) {
        guard IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted else {
            receive(.failed("Allow VibeKey in Input Monitoring, then reopen the app.", settings: .monitoring))
            return
        }
        let candidates = Self.receivers(for: source)
        guard candidates.count == 1, let device = candidates.first else {
            receive(.failed(candidates.isEmpty
                ? "Connect the selected USB receiver and start the test again."
                : "Connect only one receiver of this type, then try again."))
            return
        }
        let filter = [kIOHIDElementUsagePageKey: DJIMicSource.consumerPage] as CFDictionary
        guard let elements = IOHIDDeviceCopyMatchingElements(device, filter, 0) as? [IOHIDElement],
              elements.contains(where: Self.isButton) else {
            receive(.failed("This receiver has no supported Link button input."))
            return
        }
        // Otherwise a Link press also changes system volume.
        guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice)) == kIOReturnSuccess else {
            receive(.failed("Cannot open receiver buttons. Close other DJI button apps and try again."))
            return
        }
        self.device = device
        self.receive = receive
        IOHIDDeviceSetInputValueMatchingMultiple(device, DJIMicSource.buttonUsages.map {
            [kIOHIDElementUsagePageKey: DJIMicSource.consumerPage, kIOHIDElementUsageKey: $0]
        } as CFArray)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputValueCallback(device, { context, result, _, value in
            guard let context else { return }
            MainActor.assumeIsolated {
                let listener = Unmanaged<DJIUSBListener>.fromOpaque(context).takeUnretainedValue()
                guard result == kIOReturnSuccess else {
                    listener.fail("Receiver input stopped. Reconnect and test again.")
                    return
                }
                listener.handle(value)
            }
        }, context)
        IOHIDDeviceRegisterRemovalCallback(device, { context, _, _ in
            guard let context else { return }
            MainActor.assumeIsolated {
                let listener = Unmanaged<DJIUSBListener>.fromOpaque(context).takeUnretainedValue()
                listener.fail("USB receiver disconnected. Reconnect and test again.")
            }
        }, context)
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        receive(.ready)
    }

    func stop() {
        guard let device else { return }
        receive = nil
        IOHIDDeviceRegisterInputValueCallback(device, nil, nil)
        IOHIDDeviceRegisterRemovalCallback(device, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, 0)
        self.device = nil
    }

    static func receivers(for source: DJIMicSource) -> Set<IOHIDDevice> {
        guard !source.productIDs.isEmpty else { return [] }
        // Enumerate without opening any collection. Only the checked device above is ever seized.
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOHIDManagerOptions.independentDevices.rawValue)
        IOHIDManagerSetDeviceMatchingMultiple(manager, source.productIDs.map { product -> [String: Any] in
            [kIOHIDVendorIDKey: DJIMicSource.vendorID, kIOHIDProductIDKey: product, kIOHIDTransportKey: "USB",
             kIOHIDPrimaryUsagePageKey: DJIMicSource.consumerPage, kIOHIDPrimaryUsageKey: DJIMicSource.consumerControl]
        } as CFArray)
        return IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    }

    private static func isButton(_ element: IOHIDElement) -> Bool {
        let type = IOHIDElementGetType(element)
        return (type == kIOHIDElementTypeInput_Button || type == kIOHIDElementTypeInput_Misc)
            && DJIMicSource.buttonUsages.contains(Int(IOHIDElementGetUsage(element)))
    }

    // Disarm immediately, but let IOKit return from its callback before closing the device.
    private func fail(_ message: String) {
        let notify = receive
        receive = nil
        DispatchQueue.main.async { notify?(.failed(message)) }
    }

    private func handle(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        guard IOHIDElementGetDevice(element) == device, Self.isButton(element) else { return }
        let time = Double(AudioConvertHostTimeToNanos(IOHIDValueGetTimeStamp(value))) / 1_000_000_000
        guard DJITap.isFresh(time, at: ProcessInfo.processInfo.systemUptime) else {
            button = DJIReceiverButton()
            return
        }
        if let tap = button.receive(page: Int(IOHIDElementGetUsagePage(element)),
                                    usage: Int(IOHIDElementGetUsage(element)),
                                    value: IOHIDValueGetIntegerValue(value), at: time) {
            DispatchQueue.main.async { [weak self] in self?.receive?(.tap(tap)) }
        }
    }
}
