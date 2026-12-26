/// The parsed contents of one TZif data block (RFC 9636 §3.2).
///
/// A version 1 data block uses 32-bit transition and leap-second times;
/// a version 2+ block uses 64-bit times. Both are normalised here to
/// `Int64` so the rest of the library sees one shape.
public struct TZifDataBlock: Sendable {
    /// Transition times, strictly ascending (RFC 9636 §3.2).
    public let transitionTimes: [Int64]
    /// Transition type indices, each in [0, typeCount - 1].
    public let transitionTypes: [UInt8]
    /// Local time type records.
    public let types: [TZifLocalTimeType]
    /// NUL-terminated time zone designation strings.
    public let designations: [String]
    /// Leap-second records (occurrence, correction), strictly ascending.
    public let leapSeconds: [TZifLeapSecond]
    /// Standard/wall indicators (one per type, or empty when isstdcnt == 0).
    public let isStandard: [Bool]
    /// UT/local indicators (one per type, or empty when isutcnt == 0).
    public let isUT: [Bool]

    public init(
        transitionTimes: [Int64],
        transitionTypes: [UInt8],
        types: [TZifLocalTimeType],
        designations: [String],
        leapSeconds: [TZifLeapSecond],
        isStandard: [Bool],
        isUT: [Bool]
    ) {
        self.transitionTimes = transitionTimes
        self.transitionTypes = transitionTypes
        self.types = types
        self.designations = designations
        self.leapSeconds = leapSeconds
        self.isStandard = isStandard
        self.isUT = isUT
    }
}

/// One local time type record (RFC 9636 §3.2).
public struct TZifLocalTimeType: Sendable, Equatable {
    /// Seconds added to UT to get local time.
    public let utoff: Int32
    /// Whether this type is daylight saving time.
    public let isDST: Bool
    /// Index into the designations array.
    public let designationIndex: UInt8

    public init(utoff: Int32, isDST: Bool, designationIndex: UInt8) {
        self.utoff = utoff
        self.isDST = isDST
        self.designationIndex = designationIndex
    }
}

/// One leap-second record (RFC 9636 §3.2).
public struct TZifLeapSecond: Sendable, Equatable {
    /// The UTC time at which the correction occurs (or the table expires).
    public let occurrence: Int64
    /// The LEAPCORR value on or after the occurrence.
    public let correction: Int32

    public init(occurrence: Int64, correction: Int32) {
        self.occurrence = occurrence
        self.correction = correction
    }
}