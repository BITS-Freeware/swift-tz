import Foundation

/// The TZif reader (RFC 9636): parse a TZif file of version 1 to 4, with
/// every check the RFC makes. Malformed data is a `TZifError` carrying the
/// offset and the rule it breaks, never a crash or a hang.
public enum TZifReader {
    /// Parse a TZif file from raw bytes.
    ///
    /// - Throws: `TZifError` when the data breaks any RFC 9636 rule.
    public static func parse(_ bytes: [UInt8]) throws -> TZifFile {
        try TZifLimits.checkFileSize(bytes.count)
        var p = ByteReader(bytes)
        let (versionOctet, v1Header) = try readHeader(&p, expectVersion: nil)
        // The version octet is NUL for version 1, and the ASCII octets '2',
        // '3', '4' (0x32, 0x33, 0x34) for versions 2, 3, 4 (RFC 9636 §3.1).
        let version: Int
        switch versionOctet {
        case 0x00: version = 1
        case 0x32: version = 2
        case 0x33: version = 3
        case 0x34: version = 4
        default:
            throw TZifError(
                offset: 4, rule: "RFC 9636 §3.1",
                message: "version must be NUL (1), '2', '3', or '4', got 0x\(String(versionOctet, radix: 16))")
        }

        let v1Block = try readDataBlock(&p, header: v1Header, timeSize: 4, version: version)

        // Version 1 files end here.
        if version == 1 {
            try requireEOF(&p, rule: "RFC 9636 §3.1")
            return TZifFile(version: 1, version1: v1Block, version2: nil, tzString: nil)
        }

        // Version 2+ files carry a second header, data block, and footer.
        // The version 2+ header repeats the file's version octet.
        let (_, v2Header) = try readHeader(&p, expectVersion: versionOctet)
        let v2Block = try readDataBlock(&p, header: v2Header, timeSize: 8, version: version)
        let tzString = try readFooter(&p, version: version)

        return TZifFile(version: version, version1: v1Block, version2: v2Block, tzString: tzString)
    }

    /// Parse a TZif file from a file URL.
    public static func parse(contentsOf url: URL) throws -> TZifFile {
        let data = try Data(contentsOf: url)
        return try parse([UInt8](data))
    }
}

// MARK: - Header

/// The seven count fields of a TZif header (RFC 9636 §3.1).
struct TZifHeader {
    let isutcnt: Int
    let isstdcnt: Int
    let leapcnt: Int
    let timecnt: Int
    let typecnt: Int
    let charcnt: Int
}

/// Read a TZif header: the 4-byte magic, the version octet, 15 reserved
/// bytes, and the six counts. When `expectVersion` is given, the version
/// octet must equal it (the version 2+ header repeats the file's version
/// octet, which is NUL/'2'/'3'/'4', not the integer version).
func readHeader(_ p: inout ByteReader, expectVersion: Int?) throws -> (Int, TZifHeader) {
    let magicOffset = p.offset
    let magic = try p.take(4, rule: "RFC 9636 §3.1")
    guard magic == [0x54, 0x5A, 0x69, 0x66] else {
        throw TZifError(
            offset: magicOffset, rule: "RFC 9636 §3.1",
            message: "magic must be \"TZif\", got \(magic.map { String(format: "%02x", $0) }.joined())")
    }
    let version = Int(try p.takeU8())
    // 15 reserved bytes.
    _ = try p.take(15, rule: "RFC 9636 §3.1")

    let isutcnt = try p.takeU32()
    let isstdcnt = try p.takeU32()
    let leapcnt = try p.takeU32()
    let timecnt = try p.takeU32()
    let typecnt = try p.takeU32()
    let charcnt = try p.takeU32()

    if let expectVersion, version != expectVersion {
        throw TZifError(
            offset: 4, rule: "RFC 9636 §3.1",
            message: "version 2+ header must repeat the file version octet 0x\(String(expectVersion, radix: 16)), got 0x\(String(version, radix: 16))")
    }
    // typecnt and charcnt MUST NOT be zero (§3.1).
    if typecnt == 0 {
        throw TZifError(
            offset: p.offset - 8, rule: "RFC 9636 §3.1",
            message: "typecnt MUST NOT be zero")
    }
    if charcnt == 0 {
        throw TZifError(
            offset: p.offset - 4, rule: "RFC 9636 §3.1",
            message: "charcnt MUST NOT be zero")
    }
    // isutcnt and isstdcnt MUST be zero or equal to typecnt (§3.1).
    if isutcnt != 0 && isutcnt != typecnt {
        throw TZifError(
            offset: p.offset - 20, rule: "RFC 9636 §3.1",
            message: "isutcnt (\(isutcnt)) must be zero or typecnt (\(typecnt))")
    }
    if isstdcnt != 0 && isstdcnt != typecnt {
        throw TZifError(
            offset: p.offset - 16, rule: "RFC 9636 §3.1",
            message: "isstdcnt (\(isstdcnt)) must be zero or typecnt (\(typecnt))")
    }

    return (
        version,
        TZifHeader(
            isutcnt: isutcnt, isstdcnt: isstdcnt, leapcnt: leapcnt,
            timecnt: timecnt, typecnt: typecnt, charcnt: charcnt)
    )
}

// MARK: - Data block

/// Read one data block (RFC 9636 §3.2). `timeSize` is 4 for the version 1
/// block and 8 for the version 2+ block. `version` is the file's version,
/// passed to the leap-second check (the version-4 expiration rule applies
/// only to the version 2+ block of a version 4 file).
func readDataBlock(
    _ p: inout ByteReader, header: TZifHeader, timeSize: Int, version: Int
) throws -> TZifDataBlock {
    // Limits before allocating or looping (M5): a hostile count field must
    // not make the reader allocate without bound.
    try TZifLimits.checkCount(header.timecnt, maximum: TZifLimits.maxTransitions, what: "timecnt")
    try TZifLimits.checkCount(header.typecnt, maximum: TZifLimits.maxTypes, what: "typecnt")
    try TZifLimits.checkCount(header.leapcnt, maximum: TZifLimits.maxLeapSeconds, what: "leapcnt")
    try TZifLimits.checkCount(
        header.charcnt, maximum: TZifLimits.maxDesignationBytes, what: "charcnt")
    // Transition times.
    var transitionTimes: [Int64] = []
    transitionTimes.reserveCapacity(header.timecnt)
    for _ in 0 ..< header.timecnt {
        let t = timeSize == 4 ? Int64(try p.takeI32()) : try p.takeI64()
        transitionTimes.append(t)
    }
    // Strictly ascending (§3.2).
    if transitionTimes.count > 1 {
        for i in 1 ..< transitionTimes.count {
            if transitionTimes[i] <= transitionTimes[i - 1] {
                throw TZifError(
                    offset: p.offset - timeSize * (header.timecnt - i),
                    rule: "RFC 9636 §3.2",
                    message: "transition times must be strictly ascending; \(transitionTimes[i]) follows \(transitionTimes[i - 1])")
            }
        }
    }

    // Transition types.
    var transitionTypes: [UInt8] = []
    transitionTypes.reserveCapacity(header.timecnt)
    for i in 0 ..< header.timecnt {
        let t = try p.takeU8()
        if Int(t) >= header.typecnt {
            throw TZifError(
                offset: p.offset - 1, rule: "RFC 9636 §3.2",
                message: "transition type \(t) at index \(i) out of range [0, \(header.typecnt - 1)]")
        }
        transitionTypes.append(t)
    }

    // Local time type records.
    var types: [TZifLocalTimeType] = []
    types.reserveCapacity(header.typecnt)
    for i in 0 ..< header.typecnt {
        let utoff = try p.takeI32()
        let dstByte = try p.takeU8()
        let desigIdx = try p.takeU8()
        if dstByte > 1 {
            throw TZifError(
                offset: p.offset - 2, rule: "RFC 9636 §3.2",
                message: "isdst MUST be 0 or 1, got \(dstByte)")
        }
        if Int(desigIdx) >= header.charcnt {
            throw TZifError(
                offset: p.offset - 1, rule: "RFC 9636 §3.2",
                message: "desigidx \(desigIdx) at type \(i) out of range [0, \(header.charcnt - 1)]")
        }
        types.append(TZifLocalTimeType(utoff: utoff, isDST: dstByte == 1, designationIndex: desigIdx))
    }

    // Time zone designations. Keep the raw octets: a designation index is a
    // byte offset, and designations may overlap (one a suffix of another,
    // RFC 9636 §3.2), so the string at an index is read from the octets, not
    // from a pre-split list.
    let charBytes = try p.take(header.charcnt, rule: "RFC 9636 §3.2")
    let charStart = p.offset - header.charcnt
    try checkDesignationsTerminated(charBytes, start: charStart)
    let designations = charBytes

    // Leap-second records.
    let leapStart = p.offset
    var leapSeconds: [TZifLeapSecond] = []
    leapSeconds.reserveCapacity(header.leapcnt)
    for _ in 0 ..< header.leapcnt {
        let occur = timeSize == 4 ? Int64(try p.takeI32()) : try p.takeI64()
        let corr = try p.takeI32()
        leapSeconds.append(TZifLeapSecond(occurrence: occur, correction: corr))
    }
    try checkLeapSeconds(leapSeconds, version: version, timeSize: timeSize, start: leapStart)

    // Standard/wall indicators.
    var isStandard: [Bool] = []
    isStandard.reserveCapacity(header.isstdcnt)
    for _ in 0 ..< header.isstdcnt {
        let b = try p.takeU8()
        if b > 1 {
            throw TZifError(
                offset: p.offset - 1, rule: "RFC 9636 §3.2",
                message: "isstd MUST be 0 or 1, got \(b)")
        }
        isStandard.append(b == 1)
    }

    // UT/local indicators.
    var isUT: [Bool] = []
    isUT.reserveCapacity(header.isutcnt)
    for i in 0 ..< header.isutcnt {
        let b = try p.takeU8()
        if b > 1 {
            throw TZifError(
                offset: p.offset - 1, rule: "RFC 9636 §3.2",
                message: "isut MUST be 0 or 1, got \(b)")
        }
        // isut == 1 requires isstd == 1 (§3.2).
        if b == 1 && (header.isstdcnt == 0 || !isStandard[i]) {
            throw TZifError(
                offset: p.offset - 1, rule: "RFC 9636 §3.2",
                message: "isut == 1 requires the corresponding isstd == 1")
        }
        isUT.append(b == 1)
    }

    return TZifDataBlock(
        transitionTimes: transitionTimes,
        transitionTypes: transitionTypes,
        types: types,
        designations: designations,
        leapSeconds: leapSeconds,
        isStandard: isStandard,
        isUT: isUT)
}

/// Check that the designation octets are NUL-terminated (§3.2): a NUL MUST
/// exist at or after every designation index, and the block ends with a NUL.
func checkDesignationsTerminated(_ bytes: [UInt8], start: Int) throws {
    guard let lastNUL = bytes.lastIndex(of: 0) else {
        throw TZifError(
            offset: start,
            rule: "RFC 9636 §3.2",
            message: "time zone designations must contain a NUL octet")
    }
    if lastNUL != bytes.count - 1 {
        throw TZifError(
            offset: start + lastNUL,
            rule: "RFC 9636 §3.2",
            message: "time zone designations must end with a NUL octet; \(bytes.count - 1 - lastNUL) trailing octet(s) after the last NUL")
    }
}

/// Decode a designation's octets as ASCII (the encoding is unspecified by
/// the RFC, but designations are ASCII in practice; non-ASCII is kept as a
/// Latin-1 fallback so the reader never crashes).
func decodesASCII(_ bytes: ArraySlice<UInt8>) -> String {
    var s = ""
    s.reserveCapacity(bytes.count)
    for b in bytes {
        s.unicodeScalars.append(Unicode.Scalar(b))
    }
    return s
}

/// Check the leap-second table's ordering and correction rules (§3.2).
/// `version` is the file's version; the version-4 expiration exemption
/// (the last two records MAY share a correction) applies only to the
/// version 2+ block of a version 4 file, which is the 8-octet block.
func checkLeapSeconds(_ records: [TZifLeapSecond], version: Int?, timeSize: Int, start: Int) throws {
    // Strictly ascending occurrence (§3.2).
    if records.count > 1 {
        for i in 1 ..< records.count {
            if records[i].occurrence <= records[i - 1].occurrence {
                throw TZifError(
                    offset: start + i * (timeSize + 4),
                    rule: "RFC 9636 §3.2",
                    message: "leap-second occurrences must be strictly ascending; \(records[i].occurrence) follows \(records[i - 1].occurrence)")
            }
        }
    }
    guard !records.isEmpty else { return }
    // The first occurrence, if present, MUST be non-negative (§3.2).
    if records[0].occurrence < 0 {
        throw TZifError(
            offset: start,
            rule: "RFC 9636 §3.2",
            message: "the first leap-second occurrence MUST be non-negative, got \(records[0].occurrence)")
    }
    // Each correction after the first differs from the previous by ±1,
    // except a version 4 table's last two records MAY be equal (the
    // expiration time). The version-4 exemption applies only to the
    // version 2+ block; the version 1 block of a version 4 file is still
    // checked strictly.
    let allowExpiration = version == 4 && timeSize == 8
    if records.count > 1 {
        for i in 1 ..< records.count {
            let delta = Int(records[i].correction) - Int(records[i - 1].correction)
            if delta == 0 {
                if allowExpiration && i == records.count - 1 {
                    continue  // version 4 expiration: last two records MAY match
                }
                throw TZifError(
                    offset: start + i * (timeSize + 4),
                    rule: "RFC 9636 §3.2",
                    message: "leap-second correction \(records[i].correction) at index \(i) must differ from the previous (\(records[i - 1].correction)) by ±1")
            }
            if delta != 1 && delta != -1 {
                throw TZifError(
                    offset: start + i * (timeSize + 4),
                    rule: "RFC 9636 §3.2",
                    message: "leap-second correction \(records[i].correction) at index \(i) must differ from the previous (\(records[i - 1].correction)) by ±1, got \(delta)")
            }
        }
    }
}

// MARK: - Footer

/// Read the footer: a newline, the TZ string, a newline (§3.3). The TZ
/// string MUST NOT contain NUL octets and MUST NOT be NUL-terminated.
func readFooter(_ p: inout ByteReader, version: Int) throws -> String {
    let nl = try p.takeU8()
    guard nl == 0x0A else {
        throw TZifError(
            offset: p.offset - 1, rule: "RFC 9636 §3.3",
            message: "footer must start with a newline (0x0A), got \(String(format: "0x%02x", nl))")
    }
    var bytes: [UInt8] = []
    while true {
        let b = try p.takeU8()
        if b == 0x0A { break }
        if b == 0x00 {
            throw TZifError(
                offset: p.offset - 1, rule: "RFC 9636 §3.3",
                message: "TZ string MUST NOT contain NUL octets")
        }
        bytes.append(b)
    }
    // The version 3+ extension allows signed hours; the reader does not
    // validate the TZ string's grammar here (that is M2's job), only that
    // it is present and NUL-free.
    _ = version
    return decodesASCII(ArraySlice(bytes))
}

/// Require that the reader is at the end of the file.
func requireEOF(_ p: inout ByteReader, rule: String) throws {
    if p.offset != p.bytes.count {
        throw TZifError(
            offset: p.offset, rule: rule,
            message: "\(p.bytes.count - p.offset) trailing octet(s) after the end of the file")
    }
}