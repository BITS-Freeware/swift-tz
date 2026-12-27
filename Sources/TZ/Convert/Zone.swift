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

    /// The index of the first element greater than or equal to `value` (the
    /// standard binary-search lower bound).
    static func lowerBound(_ array: [Int64], _ value: Int64) -> Int {
        var lo = 0
        var hi = array.count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if array[mid] < value {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo
    }

    /// Every transition in `[from, to)`: the instants at which the zone's
    /// local time changes, each with the local time in effect AT that instant
    /// (the new offset, abbreviation, and DST flag), in ascending order.
    ///
    /// The transitions come from the file's transition table; past the last
    /// table transition, from the footer's POSIX TZ rules when the string is
    /// non-empty (RFC 9636 §3.2). This is the list a `zdump -v` fixture
    /// records, so a conformance test can compare it entry by entry.
    public func transitions(inRange from: Int64, to: Int64) -> [Transition] {
        var out: [Transition] = []
        let block = file.effective
        // The transition table, in range. A transition whose offset, DST flag,
        // and abbreviation all equal the previous transition's is a no-op the
        // reference `zdump` does not report (it prints a line only when the
        // local time changes), so it is skipped here too.
        let lo = Self.upperBound(transitionTimes, from)
        var i = lo
        var prev: Transition?
        while i < transitionTimes.count, transitionTimes[i] < to {
            let t = transitionTimes[i]
            let typeIndex = Int(block.transitionTypes[i])
            let type = block.types[typeIndex]
            let tr = Transition(
                utc: t,
                offset: Int(type.utoff),
                abbreviation: designation(block, type),
                isDST: type.isDST)
            // The first transition in the range is always reported; later ones
            // are compared against the previous reported transition.
            if let prev, prev.offset == tr.offset, prev.isDST == tr.isDST,
               prev.abbreviation == tr.abbreviation {
                i += 1
                continue
            }
            out.append(tr)
            prev = tr
            i += 1
        }
        // Past the last table transition, the footer governs. The footer's
        // first transition is the first one STRICTLY AFTER the last table
        // transition (the table already records the transition at tableEnd;
        // the footer picks up from there). Start the footer walk one second
        // past the last table transition so the boundary is not doubled.
        let tableEnd = transitionTimes.last
        if let posix {
            let footerStart: Int64
            if tableEnd == nil {
                footerStart = from
            } else if from > tableEnd! {
                footerStart = from
            } else {
                footerStart = tableEnd! + 1
            }
            if footerStart < to {
                out += footerTransitions(posix: posix, from: max(footerStart, from), to: to)
            }
        }
        out.sort { $0.utc < $1.utc }
        return out
    }

    /// The transitions the POSIX footer rules produce in `[from, to)`, found
    /// by walking the years the range spans.
    private func footerTransitions(posix: POSTZString, from: Int64, to: Int64) -> [Transition] {
        var out: [Transition] = []
        let startYear = POSTZEvaluator.utcYear(from) - 1
        let endYear = POSTZEvaluator.utcYear(to) + 1
        for year in startYear ... endYear {
            for tr in POSTZEvaluator.transitions(inYear: year, tz: posix) {
                guard tr.utc >= from, tr.utc < to else { continue }
                let r = POSTZEvaluator.offset(at: tr.utc, in: posix)
                out.append(
                    Transition(
                        utc: tr.utc, offset: r.offset, abbreviation: r.abbr, isDST: r.isDST))
            }
        }
        return out
    }

    /// One transition: the instant it happens and the local time in effect
    /// at that instant.
    public struct Transition: Sendable, Equatable {
        /// The UTC instant of the transition.
        public let utc: Int64
        /// Seconds added to UTC at the transition (positive east).
        public let offset: Int
        /// The abbreviation in effect at the transition.
        public let abbreviation: String
        /// Whether the transition is into daylight saving time.
        public let isDST: Bool

        public init(utc: Int64, offset: Int, abbreviation: String, isDST: Bool) {
            self.utc = utc
            self.offset = offset
            self.abbreviation = abbreviation
            self.isDST = isDST
        }
    }
}