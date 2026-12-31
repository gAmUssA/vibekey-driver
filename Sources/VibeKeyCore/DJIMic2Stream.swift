import Foundation

/// Passive Mic 2 Serial Port Profile notifications. The Mic Mini uses a different wire format.
public struct DJIMic2Stream: Sendable {
    public static let reportTimeout: TimeInterval = 3
    private var buffer: [UInt8] = []
    private var pendingSince: TimeInterval?
    private var link = Mic2Link()
    private var sideband = Mic2Sideband()
    public var lastReport: TimeInterval? { link.lastReport ?? sideband.lastReport }

    public init() {}

    public static func matches(name: String) -> Bool {
        let label = name.trimmingCharacters(in: .whitespaces).uppercased()
        for prefix in ["DJI-MIC2", "DJI MIC 2", "DJI MIC2", "DJIMIC2"] {
            if label == prefix { return true }
            guard label.hasPrefix(prefix + "-") else { continue }
            let suffix = label.dropFirst(prefix.count + 1)
            return [4, 6].contains(suffix.count) && suffix.allSatisfy { $0.isASCII && $0.isHexDigit }
        }
        return false
    }

    /// Require exactly one advertised standard serial port. Never try a guessed channel.
    public static func channel(standardPorts: [UInt8?]) -> UInt8? {
        standardPorts == [10] ? 10 : nil
    }

    /// A callback can split or coalesce packets. Carry over only unfinished data and button state.
    public mutating func receive(_ data: Data, at time: TimeInterval) -> [DJITap] {
        if let pendingSince, !DJITap.isFresh(pendingSince, at: time) { self = DJIMic2Stream() }
        let carried = buffer.count
        let began = pendingSince ?? time
        buffer.append(contentsOf: data)
        var taps: [DJITap] = []
        var cursor = 0
        while buffer.count - cursor >= 3 {
            let tag = buffer[cursor + 1]
            let length = Int(buffer[cursor + 2])
            guard buffer[cursor] == 0xAA, tag == 0 || tag == 0x14,
                  length >= 13 || (tag == 0x14 && length == 0) else {
                resetButtons()
                cursor += 1
                continue
            }
            let start = cursor + 3 + (tag == 0x14 ? 625 : 0)
            let end = start + length
            guard end < buffer.count else { break }
            guard buffer[end] == 0xA5, validBlocks(from: cursor + 3, to: start) else {
                resetButtons()
                cursor += 1
                continue
            }
            if let tap = parse(blocks: (cursor + 3)..<start, control: start..<end,
                               began: cursor < carried ? began : time, at: time) {
                taps.append(tap)
            }
            cursor = end + 1
        }
        pendingSince = cursor == buffer.count ? nil : (cursor < carried ? began : time)
        buffer.removeFirst(cursor)
        return taps
    }

    private mutating func resetButtons() {
        link = Mic2Link()
        sideband = Mic2Sideband()
    }

    private mutating func parse(blocks: Range<Int>, control: Range<Int>,
                                began: TimeInterval, at time: TimeInterval) -> DJITap? {
        let frame = Array(buffer[control])
        guard frame.isEmpty || Self.validFrame(frame) else {
            resetButtons()
            return nil
        }
        if frame.count == 58, frame[4] == 0x3A, frame[5] == 2,
           frame[8...10].elementsEqual([0, 2, 0xFF]) {
            let sequence = UInt16(frame[6]) | UInt16(frame[7]) << 8
            guard link.observe(sequence: sequence, flags: frame[20], at: time) else { return nil }
            return DJITap(began: began, ended: time)
        }

        // Prefer explicit Link reports when present. Never act on both formats for one press.
        guard link.lastReport == nil else { return nil }
        var tap: DJITap?
        for offset in stride(from: blocks.lowerBound, to: blocks.upperBound, by: 125) {
            guard buffer[offset + 10] == 0x10 else {
                sideband = Mic2Sideband()
                continue
            }
            tap = sideband.receive(buffer[offset + 11], sequence: buffer[offset + 12],
                                   began: began, at: time) ?? tap
        }
        return tap
    }

    // Each extended envelope carries five 125-byte blocks. Skip the compressed voice payloads.
    private func validBlocks(from start: Int, to end: Int) -> Bool {
        stride(from: start, to: end, by: 125).allSatisfy { offset in
            buffer[(offset + 6)...(offset + 8)].elementsEqual([0x55, 0x77, 5]) && buffer[offset + 124] == 0
        }
    }

    static func crc8(_ bytes: ArraySlice<UInt8>) -> UInt8 {
        var header: UInt8 = 0x77
        for byte in bytes {
            header ^= byte
            for _ in 0..<8 { header = (header >> 1) ^ (header & 1 == 1 ? 0x8C : 0) }
        }
        return header
    }

    static func validFrame(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 13, bytes[0] == 0x55, Int(bytes[1]) == bytes.count,
              bytes[2] == 4, crc8(bytes.prefix(3)) == bytes[3] else { return false }
        var crc: UInt16 = 0x3692
        for byte in bytes.dropLast(2) {
            crc ^= UInt16(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 1 ? 0x8408 : 0) }
        }
        let index = bytes.count - 2
        return crc == UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8
    }
}

/// One status byte arrives in each 125-byte block. The intervening padding is not a release.
struct Mic2Sideband: Sendable {
    private var bytes: [UInt8] = []
    private var sequence: UInt8?
    private var firstByte: TimeInterval = 0
    private var pressed: Bool?
    private(set) var lastReport: TimeInterval?

    mutating func receive(_ value: UInt8, sequence: UInt8,
                          began: TimeInterval, at time: TimeInterval) -> DJITap? {
        if let previous = self.sequence, sequence != previous &+ 1 { self = Self() }
        self.sequence = sequence
        if bytes.isEmpty {
            guard value == 0x55 else { return nil }
            firstByte = began
        }
        bytes.append(value)
        guard bytes.count == 22 else { return nil }
        defer { bytes.removeAll(keepingCapacity: true) }
        guard bytes[1] == 0x16, bytes[2] == 5, bytes[4...8].elementsEqual([0x19, 0, 0, 1, 0x77]),
              bytes[12] <= 1, DJIMic2Stream.crc8(bytes[10...]) == bytes[9],
              DJITap.isFresh(firstByte, at: time) else {
            pressed = nil
            return nil
        }
        let down = bytes[12] == 1
        defer {
            pressed = down
            lastReport = time
        }
        guard let lastReport, (0...DJIMic2Stream.reportTimeout).contains(time - lastReport),
              pressed == false, down else { return nil }
        return DJITap(began: firstByte, ended: time)
    }
}

struct Mic2Link: Sendable {
    private var previous: (sequence: UInt16, pressed: Bool)?
    private(set) var lastReport: TimeInterval?

    mutating func observe(sequence: UInt16, flags: UInt8, at time: TimeInterval) -> Bool {
        if let lastReport, !(0...DJIMic2Stream.reportTimeout).contains(time - lastReport) { previous = nil }
        if let previous {
            let distance = sequence &- previous.sequence
            guard (1..<0x8000).contains(distance) else { return false }
        }
        let pressed = flags & 0x08 != 0
        let rising = previous?.pressed == false && pressed
        previous = (sequence, pressed)
        lastReport = time
        return rising
    }
}
