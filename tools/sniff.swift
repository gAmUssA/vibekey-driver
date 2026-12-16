// Read-only HID sniffer for the Olanzi VibeKey (USB "AU05", VID 0xFFF1 PID 0x00DD).
// Prints every input report from all of the device's HID interfaces. Sends nothing.
// Run: swift tools/sniff.swift   (terminal needs Input Monitoring permission)
import Foundation
import IOKit.hid

let vendorID = 0xFFF1
let productID = 0x00DD

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID] as CFDictionary)

func hex(_ p: UnsafeMutablePointer<UInt8>, _ n: CFIndex) -> String {
    (0..<n).map { String(format: "%02x", p[$0]) }.joined(separator: " ")
}

let start = Date()
let callback: IOHIDReportCallback = { context, _, sender, _, reportID, report, length in
    let device = Unmanaged<IOHIDDevice>.fromOpaque(sender!).takeUnretainedValue()
    let page = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? -1
    let t = String(format: "%8.3f", Date().timeIntervalSince(start))
    print("\(t) page=0x\(String(page, radix: 16)) id=\(reportID) len=\(length): \(hex(report, length))")
    fflush(stdout)
}

IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, device in
    let page = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int ?? -1
    let size = IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int ?? 64
    let rc = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
    print("attached interface page=0x\(String(page, radix: 16)) maxInput=\(size) open=\(rc == kIOReturnSuccess ? "ok" : "denied (Input Monitoring)")")
    let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: max(size, 64))
    IOHIDDeviceRegisterInputReportCallback(device, buf, max(size, 64), callback, nil)
}, nil)

IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
// Devices are opened one by one: macOS denies keyboard-type interfaces without
// Input Monitoring, but the vendor and consumer interfaces may still open.
print("listening for VibeKey reports; Ctrl-C to stop")
CFRunLoopRun()
