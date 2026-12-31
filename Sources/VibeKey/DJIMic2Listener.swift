import CoreBluetooth
import Foundation
import IOBluetooth
import os
import VibeKeyCore

/// Open only the serial service of an already connected transmitter. No scanning or device commands.
@MainActor
final class DJIMic2Listener: NSObject, DJIMicInput, CBCentralManagerDelegate {
    private var receive: ((DJIMicEvent) -> Void)?
    private var permission: CBCentralManager?
    private var channel: IOBluetoothRFCOMMChannel?
    private var sink: Mic2ChannelSink?
    private var timeout: Timer?
    private var lastReport: TimeInterval?

    func start(_ receive: @escaping (DJIMicEvent) -> Void) {
        guard Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription") != nil else {
            receive(.failed("Open VibeKey.app to use Bluetooth."))
            return
        }
        self.receive = receive
        permission = CBCentralManager(delegate: self, queue: .main,
                                      options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    func stop() {
        receive = nil
        timeout?.invalidate()
        timeout = nil
        permission?.delegate = nil
        permission = nil
        _ = channel?.setDelegate(nil)
        _ = channel?.close()
        channel = nil
        sink = nil
        lastReport = nil
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        // Core Bluetooth delivers this callback on the main queue specified at start.
        MainActor.assumeIsolated { updateBluetooth() }
    }

    private func updateBluetooth() {
        guard let permission else { return }
        switch permission.state {
        case .unknown, .resetting: return
        case .unauthorized:
            receive?(.failed("Allow VibeKey in Privacy & Security → Bluetooth, then try again."))
        case .poweredOn:
            if channel == nil { connect() }
        default:
            receive?(.failed("Turn on Bluetooth, connect the Mic 2 and try again."))
        }
    }

    private func connect() {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        let devices = paired.filter { DJIMic2Stream.matches(name: $0.name ?? "") && $0.isConnected() }
        guard devices.count == 1, let device = devices.first else {
            receive?(.failed(devices.isEmpty
                ? "Connect the Mic 2 transmitter in Bluetooth settings, then try again."
                : "Connect only one Mic 2 transmitter, then try again."))
            return
        }
        guard let port = serialPort(of: device) else {
            receive?(.failed("No compatible Mic 2 serial service. Reconnect the transmitter and try again."))
            return
        }
        let sink = Mic2ChannelSink { [weak self] event in self?.handle(event) }
        self.sink = sink
        var pending: IOBluetoothRFCOMMChannel?
        let result = device.openRFCOMMChannelAsync(&pending, withChannelID: port, delegate: sink)
        channel = pending
        guard result == kIOReturnSuccess, pending != nil else {
            receive?(.failed("Cannot open Mic 2. Close other mic utilities and reconnect."))
            return
        }
        let started = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let deadline = self.lastReport.map { $0 + DJIMic2Stream.reportTimeout } ?? (started + 8)
                if now > deadline {
                    self.receive?(.failed("No Mic 2 button reports. Try another audio input and test again."))
                }
            }
        }
        timeout = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func serialPort(of device: IOBluetoothDevice) -> UInt8? {
        guard let serial = IOBluetoothSDPUUID(uuid16: 0x1101) else { return nil }
        let records = device.services as? [IOBluetoothSDPServiceRecord] ?? []
        let ports = records.filter { $0.hasService(from: [serial]) }.map { service -> UInt8? in
            var port: BluetoothRFCOMMChannelID = 0
            return service.getRFCOMMChannelID(&port) == kIOReturnSuccess ? port : nil
        }
        return DJIMic2Stream.channel(standardPorts: ports)
    }

    private func handle(_ event: Mic2ChannelSink.Event) {
        guard let channel else { return }
        switch event {
        case .closed:
            receive?(.failed("Mic 2 disconnected. Reconnect and test again."))
        case let .report(time, taps):
            guard channel.isOpen() else {
                receive?(.failed("Mic 2 disconnected. Reconnect and test again."))
                return
            }
            if let lastReport, time > lastReport + DJIMic2Stream.reportTimeout {
                receive?(.failed("Mic 2 reports stopped. Test again before sending shortcuts."))
                return
            }
            if lastReport == nil { receive?(.ready) }
            lastReport = time
            for tap in taps { receive?(.tap(tap)) }
        }
    }
}

/// Parse in the RFCOMM callback. Only timestamps and button edges cross to the UI queue.
private final class Mic2ChannelSink: NSObject, IOBluetoothRFCOMMChannelDelegate {
    enum Event: Sendable {
        case report(TimeInterval, [DJITap])
        case closed
    }

    private let stream = OSAllocatedUnfairLock(initialState: DJIMic2Stream())
    private let deliver: @MainActor @Sendable (Event) -> Void

    init(deliver: @escaping @MainActor @Sendable (Event) -> Void) {
        self.deliver = deliver
    }

    func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        if status != kIOReturnSuccess { DispatchQueue.main.async { [deliver] in deliver(.closed) } }
    }

    func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
        DispatchQueue.main.async { [deliver] in deliver(.closed) }
    }

    func rfcommChannelData(_ channel: IOBluetoothRFCOMMChannel!, data pointer: UnsafeMutableRawPointer!, length: Int) {
        guard let pointer, (1...65535).contains(length) else {
            DispatchQueue.main.async { [deliver] in deliver(.closed) }
            return
        }
        let time = ProcessInfo.processInfo.systemUptime
        let data = Data(bytes: pointer, count: length)
        stream.withLock { [deliver] decoder in
            let previous = decoder.lastReport
            let taps = decoder.receive(data, at: time)
            guard let latest = decoder.lastReport, latest != previous else { return }
            DispatchQueue.main.async { deliver(.report(latest, taps)) }
        }
    }
}
