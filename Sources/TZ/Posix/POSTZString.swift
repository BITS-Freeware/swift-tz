/// A parsed POSIX TZ string (RFC 9636 §3.3 and its extensions): the
/// standard-time part and, when present, the daylight-saving part.
///
/// Grammar (POSIX §8.3 as extended by RFC 9636 §3.3.2):
///
///     TZ string := std offset [dst [offset] [,start[/time][,end[/time]]]]
///     std/dst   := a name: three or more alphanumerics, or a quoted
///                  "<...>" sequence of any characters except ">"
///     offset    := [+-]hh[:mm[:ss]]  (the RFC extends hh to -167..167)
///     start/end := the rule for when DST begins/ends (see TZRule)
///
/// The offset is the seconds to ADD to UTC to get local time, so it is
/// positive east of Greenwich and negative west (POSIX sign convention,
/// opposite of the everyday "+01:00" notation).
public struct POSTZString: Sendable, Equatable {
    /// The standard-time abbreviation.
    public let standardName: String
    /// Seconds added to UTC for standard time (POSIX sign: west is
    /// negative).
    public let standardOffset: Int
    /// The daylight-saving abbreviation, or nil when the string has no DST
    /// part.
    public let daylightName: String?
    /// Seconds added to UTC for daylight saving time, or nil when there is
    /// no DST part.
    public let daylightOffset: Int?
    /// The rule for when DST starts (the first of the two comma rules), or
    /// nil when there is no DST part.
    public let start: TZRule?
    /// The rule for when DST ends, or nil when there is no DST part.
    public let end: TZRule?

    public init(
        standardName: String,
        standardOffset: Int,
        daylightName: String?,
        daylightOffset: Int?,
        start: TZRule?,
        end: TZRule?
    ) {
        self.standardName = standardName
        self.standardOffset = standardOffset
        self.daylightName = daylightName
        self.daylightOffset = daylightOffset
        self.start = start
        self.end = end
    }

    /// Whether the string has a daylight-saving part.
    public var hasDaylight: Bool {
        daylightName != nil && daylightOffset != nil && start != nil && end != nil
    }
}

/// When a DST transition happens: a POSIX rule (Jn, n, or Mm.w.d) with an
/// optional local time of day.
public struct TZRule: Sendable, Equatable {
    /// The rule kind.
    public enum Kind: Sendable, Equatable {
        /// `Jn`: the Julian day n (1..365, no leap days) in March-or-later.
        case julian(Int)
        /// `n`: the zero-based day n (0..365, leap days counted) from
        /// January 1.
        case zeroBased(Int)
        /// `Mm.w.d`: month m (1..12), week w (1..5, 5 = last), day d (0 =
        /// Sunday .. 6 = Saturday).
        case monthWeekDay(Int, Int, Int)
    }

    public let kind: Kind
    /// The local time of day the transition happens, in seconds since
    /// local midnight (default 02:00:00 = 7200).
    public let time: Int

    public init(kind: Kind, time: Int = 7200) {
        self.kind = kind
        self.time = time
    }
}