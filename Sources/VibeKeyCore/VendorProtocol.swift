/// Ulanzi's vendor protocol on the VibeKey's HID interface 3 (usage page 0xFFFC, report 0x55). See PROTOCOL.md.
/// Every report is `0x55` + the first 63 bytes of a 64-byte plaintext TEA-encrypted in ECB mode.
public enum VendorProtocol {
    public static let reportID: UInt8 = 0x55
    public static let reportLength = 64

    /// TEA key the Ulanzi Studio SDK (Ulanzi_Studio.dylib 2.0.55) loads at runtime, as little-endian words.
    static let key: [UInt32] = [0xCAA5BACA, 0xBC2A8A6D, 0xCA5A9EBA, 0x9BB88BCA]
    private static let delta: UInt32 = 0x9E37_79B9
    private static let rounds = 32

    public static func encrypt(block: [UInt8]) -> [UInt8] {
        var v0 = word(block, 0), v1 = word(block, 4), sum: UInt32 = 0
        for _ in 0..<rounds {
            sum &+= delta
            v0 &+= ((v1 << 4) &+ key[0]) ^ (v1 &+ sum) ^ ((v1 >> 5) &+ key[1])
            v1 &+= ((v0 << 4) &+ key[2]) ^ (v0 &+ sum) ^ ((v0 >> 5) &+ key[3])
        }
        return bytes(v0) + bytes(v1)
    }

    public static func decrypt(block: [UInt8]) -> [UInt8] {
        var v0 = word(block, 0), v1 = word(block, 4), sum = delta &* UInt32(rounds)
        for _ in 0..<rounds {
            v1 &-= ((v0 << 4) &+ key[2]) ^ (v0 &+ sum) ^ ((v0 >> 5) &+ key[3])
            v0 &-= ((v1 << 4) &+ key[0]) ^ (v1 &+ sum) ^ ((v1 >> 5) &+ key[1])
            sum &-= delta
        }
        return bytes(v0) + bytes(v1)
    }

    /// Full 64-byte output report (report ID included) for a plaintext message of at most 63 bytes.
    public static func report(message: [UInt8]) -> [UInt8] {
        precondition(message.count < reportLength, "message must fit in one report")
        let padded = message + [UInt8](repeating: 0, count: reportLength - message.count)
        let cipher = stride(from: 0, to: reportLength, by: 8).flatMap { encrypt(block: Array(padded[$0..<$0 + 8])) }
        return [reportID] + cipher.prefix(reportLength - 1)
    }

    /// Plaintext of a 64-byte input or output report; trailing zero padding is removed. Nil for other reports.
    public static func message(report: [UInt8]) -> [UInt8]? {
        guard report.count == reportLength, report[0] == reportID else { return nil }
        let body = Array(report[1...])
        let plain = stride(from: 0, to: 56, by: 8).flatMap { decrypt(block: Array(body[$0..<$0 + 8])) }
        return Array(plain.reversed().drop(while: { $0 == 0 }).reversed())
    }

    private static func word(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }

    private static func bytes(_ w: UInt32) -> [UInt8] {
        [UInt8(w & 0xFF), UInt8(w >> 8 & 0xFF), UInt8(w >> 16 & 0xFF), UInt8(w >> 24)]
    }
}
