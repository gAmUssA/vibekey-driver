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
    private var connection: DJIMic2Connection?

    var connectionID: String? { channel?.getDevice()?.addressString }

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
        connection = nil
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

    static func connectedDevices() -> [IOBluetoothDevice] {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        return paired.filter { DJIMic2Stream.matches(name: $0.name ?? "") && $0.isConnected() }
    }

    private func connect() {
        let devices = Self.connectedDevices()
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
        connection = DJIMic2Connection(started: ProcessInfo.processInfo.systemUptime)
        receive?(.progress("Opening the Mic 2 button channel…"))
        var pending: IOBluetoothRFCOMMChannel?
        let result = device.openRFCOMMChannelAsync(&pending, withChannelID: port, delegate: sink)
        channel = pending
        guard result == kIOReturnSuccess, pending != nil else {
            receive?(.failed(Self.openFailure))
            return
        }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkConnection() }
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

    private static let openFailure = "Mic 2 button channel didn’t open. Disconnect and reconnect in Bluetooth settings."
    private static let disconnected = "Mic 2 disconnected. Reconnect and test again."

    private func checkConnection() {
        guard let connection, let channel else { return }
        if channel.getDevice()?.isConnected() != true || (connection.phase != .opening && !channel.isOpen()) {
            receiveDisconnected()
        } else if connection.expired(at: ProcessInfo.processInfo.systemUptime) {
            timedOut(connection.phase)
        }
    }

    private func timedOut(_ phase: DJIMic2Connection.Phase) {
        let message = switch phase {
        case .opening: Self.openFailure
        case .waitingForData: "Mic 2 opened but sent no data. Close other mic apps and reconnect in Bluetooth settings."
        case .waitingForReports: "No Link status. Choose a different sound input and output, then test again."
        case .ready: "Mic 2 reports stopped. Check your audio input and output, then test again."
        }
        receive?(.failed(message))
    }

    private func handle(_ event: Mic2ChannelSink.Event) {
        guard let channel, let phase = connection?.phase else { return }
        switch event {
        case let .opened(time):
            guard phase == .opening else { return }
            connection?.opened(at: time)
            receive?(.progress("Connected. Waiting for Mic 2 data…"))
        case let .receiving(time):
            guard phase != .ready else { return }
            connection?.receivedData(at: time)
            receive?(.progress("Receiving Mic 2 data. Waiting for Link status…"))
        case .closed:
            receive?(.failed(phase == .opening ? Self.openFailure : Self.disconnected))
        case let .report(time, taps):
            guard channel.isOpen() else { return receiveDisconnected() }
            guard connection?.report(at: time) == true else { return timedOut(phase) }
            if phase != .ready { receive?(.ready) }
            taps.forEach { receive?(.tap($0)) }
        }
    }

    private func receiveDisconnected() {
        receive?(.failed(Self.disconnected))
    }
}

/// Only connection milestones, timestamps and button edges cross to the UI queue.
private final class Mic2ChannelSink: NSObject, IOBluetoothRFCOMMChannelDelegate {
    enum Event: Sendable {
        case opened(TimeInterval)
        case receiving(TimeInterval)
        case report(TimeInterval, [DJITap])
        case closed
    }

    private let stream = OSAllocatedUnfairLock(initialState: (decoder: DJIMic2Stream(), first: true))
    private let deliver: @MainActor @Sendable (Event) -> Void

    init(deliver: @escaping @MainActor @Sendable (Event) -> Void) {
        self.deliver = deliver
    }

    func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        let event: Event = status == kIOReturnSuccess && channel?.isOpen() == true
            ? .opened(ProcessInfo.processInfo.systemUptime) : .closed
        DispatchQueue.main.async { [deliver] in deliver(event) }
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
        stream.withLock { [deliver] stream in
            if stream.first {
                stream.first = false
                DispatchQueue.main.async { deliver(.receiving(time)) }
            }
            let previous = stream.decoder.lastReport
            let taps = stream.decoder.receive(data, at: time)
            guard let latest = stream.decoder.lastReport, latest != previous else { return }
            DispatchQueue.main.async { deliver(.report(latest, taps)) }
        }
    }
}
