import Foundation

/// Passive Mic 2 Serial Port Profile notifications. The Mic Mini uses a different wire format.
public struct DJIMic2Stream: Sendable {
    public static let reportTimeout: TimeInterval = 3
    private var buffer: [UInt8] = []
    private var pendingSince: TimeInterval?
    private var link = Mic2Link()
    public var lastReport: TimeInterval? { link.lastReport }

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

    /// A callback can split or coalesce packets. Only an unfinished envelope survives the call.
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
                link = Mic2Link()
                cursor += 1
                continue
            }
            let start = cursor + 3 + (tag == 0x14 ? 625 : 0)
            let end = start + length
            guard end < buffer.count else { break }
            guard buffer[end] == 0xA5, validBlocks(from: cursor + 3, to: start) else {
                link = Mic2Link()
                cursor += 1
                continue
            }
            let receivedAt = cursor < carried ? began : time
            cursor = end + 1
            guard length > 0 else { continue }
            let frame = Array(buffer[start..<end])
            guard Self.validFrame(frame) else {
                link = Mic2Link()
                continue
            }
            guard length == 58, frame[4] == 0x3A, frame[5] == 2,
                  frame[8...10].elementsEqual([0, 2, 0xFF]) else { continue }
            let sequence = UInt16(frame[6]) | UInt16(frame[7]) << 8
            if link.observe(sequence: sequence, flags: frame[20], at: time) {
                taps.append(DJITap(began: receivedAt, ended: time))
            }
        }
        pendingSince = cursor == buffer.count ? nil : (cursor < carried ? began : time)
        buffer.removeFirst(cursor)
        return taps
    }

    // Each extended envelope carries five 125-byte blocks. Skip the compressed voice payloads.
    private func validBlocks(from start: Int, to end: Int) -> Bool {
        stride(from: start, to: end, by: 125).allSatisfy { offset in
            buffer[(offset + 6)...(offset + 8)].elementsEqual([0x55, 0x77, 5]) && buffer[offset + 124] == 0
        }
    }

    static func validFrame(_ bytes: [UInt8]) -> Bool {
        guard bytes.count >= 13, bytes[0] == 0x55, Int(bytes[1]) == bytes.count,
              bytes[2] == 4 else { return false }
        var header: UInt8 = 0x77
        for byte in bytes.prefix(3) {
            header ^= byte
            for _ in 0..<8 { header = (header >> 1) ^ (header & 1 == 1 ? 0x8C : 0) }
        }
        guard header == bytes[3] else { return false }
        var crc: UInt16 = 0x3692
        for byte in bytes.dropLast(2) {
            crc ^= UInt16(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 1 ? 0x8408 : 0) }
        }
        let index = bytes.count - 2
        return crc == UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8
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
