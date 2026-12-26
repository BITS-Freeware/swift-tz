/// A big-endian byte reader over a TZif file's octets, with bounds checks
/// that raise `TZifError` instead of trapping.
struct ByteReader {
    let bytes: [UInt8]
    var offset: Int = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// Take `n` octets, or throw when the file is too short.
    mutating func take(_ n: Int, rule: String) throws -> [UInt8] {
        guard n >= 0, offset + n <= bytes.count else {
            throw TZifError(
                offset: offset, rule: rule,
                message: "file ended: needed \(n) octet(s) at offset \(offset), only \(bytes.count - offset) left")
        }
        defer { offset += n }
        return Array(bytes[offset ..< offset + n])
    }

    mutating func takeU8() throws -> UInt8 {
        let b = try take(1, rule: "RFC 9636")
        return b[0]
    }

    mutating func takeU32() throws -> Int {
        let b = try take(4, rule: "RFC 9636")
        return Int(b[0]) << 24 | Int(b[1]) << 16 | Int(b[2]) << 8 | Int(b[3])
    }

    mutating func takeI32() throws -> Int32 {
        Int32(truncatingIfNeeded: try takeU32())
    }

    mutating func takeI64() throws -> Int64 {
        let b = try take(8, rule: "RFC 9636")
        var v: Int64 = 0
        for x in b {
            v = (v << 8) | Int64(x)
        }
        return v
    }
}