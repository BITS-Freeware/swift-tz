/// A time zone: the parsed TZif data plus the footer's POSIX TZ string,
/// with UTC-to-local conversion.
///
/// The offset, abbreviation, and DST flag at an instant come from the last
/// transition at or before that instant; past the last transition, from the
/// footer's POSIX TZ string when it is non-empty. The search over the
/// transition times is a binary search, so lookup is O(log n) in the
/// transition count.
public struct Zone: Sendable {
    /// The zone's canonical name (e.g. "Europe/Berlin").
    public let name: String
    /// The parsed TZif file.
    public let file: TZifFile
    /// The footer's POSIX TZ string, parsed (nil when empty or unparseable).
    public let posix: POSTZString?

    /// The transition times of the effective data block, ascending.
    public let transitionTimes: [Int64]

    init(name: String, file: TZifFile) {
        self.name = name
        self.file = file
        self.posix = file.tzString.flatMap { $0.isEmpty ? nil : POSTZParser.parse($0) }
        self.transitionTimes = file.effective.transitionTimes
    }

    /// Parse a zone from a TZif file's bytes.
    public init(name: String, bytes: [UInt8]) throws {
        self.init(name: name, file: try TZifReader.parse(bytes))
    }

    /// The result of converting an instant to local time: the UTC offset,
    /// the abbreviation, and whether it is daylight saving time.
    public struct LocalTime: Sendable, Equatable {
        /// Seconds to add to UTC to get local time (positive east).
        public let offset: Int
        /// The time zone abbreviation.
        public let abbreviation: String
        /// Whether this instant is in daylight saving time.
        public let isDST: Bool

        public init(offset: Int, abbreviation: String, isDST: Bool) {
            self.offset = offset
            self.abbreviation = abbreviation
            self.isDST = isDST
        }
    }

    /// The local time at the given UTC instant.
    ///
    /// The offset comes from the last transition at or before the instant;
    /// past the last transition, from the footer's POSIX TZ string when the
    /// file has one and it is non-empty. Before the first transition, time
    /// type 0 applies (RFC 9636 §3.2).
    public func localTime(at utc: Int64) -> LocalTime {
        let block = file.effective
        // Past the last transition, the footer's POSIX TZ string governs when
        // it is non-empty (RFC 9636 §3.2): the transition table ends, and the
        // rules after it come from the footer. zdump computes those transitions
        // from the footer, so the conformance fixtures include them.
        if let last = transitionTimes.last, utc >= last, let posix {
            let r = POSTZEvaluator.offset(at: utc, in: posix)
            return LocalTime(offset: r.offset, abbreviation: r.abbr, isDST: r.isDST)
        }
        // Binary search: the index of the last transition <= utc.
        let idx = Self.upperBound(transitionTimes, utc) - 1
        if idx >= 0 {
            let typeIndex = Int(block.transitionTypes[idx])
            let type = block.types[typeIndex]
            let abbr = designation(block, type)
            return LocalTime(offset: Int(type.utoff), abbreviation: abbr, isDST: type.isDST)
        }
        // Before the first transition: time type 0.
        if !block.types.isEmpty {
            let type = block.types[0]
            return LocalTime(
                offset: Int(type.utoff), abbreviation: designation(block, type), isDST: type.isDST)
        }
        // No transitions and no types: fall back to the footer.
        if let posix {
            let r = POSTZEvaluator.offset(at: utc, in: posix)
            return LocalTime(offset: r.offset, abbreviation: r.abbr, isDST: r.isDST)
        }
        return LocalTime(offset: 0, abbreviation: "", isDST: false)
    }

    /// The abbreviation a time type designates.
    ///
    /// The `desigidx` field is a BYTE offset into the designations octets
    /// (RFC 9636 §3.2); the block reads the NUL-terminated string at it.
    private func designation(_ block: TZifDataBlock, _ type: TZifLocalTimeType) -> String {
        block.designation(at: Int(type.designationIndex))
    }

    /// The index of the first element strictly greater than `value` (the
    /// standard binary-search upper bound).
    static func upperBound(_ array: [Int64], _ value: Int64) -> Int {
        var lo = 0
        var hi = array.count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if array[mid] <= value {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo
    }
}