import Foundation

/// Evaluate a POSIX TZ string: the offset and abbreviation at any instant,
/// and every DST transition in a year.
///
/// The evaluator works in UTC. A POSIX TZ string describes the rules after
/// the last TZif transition; the local time at an instant is UTC plus the
/// offset the rules give at that instant. The DST transitions are found by
/// walking the year's rules and solving for the UTC instant of each.
public enum POSTZEvaluator {
    /// The UTC offset (seconds to add to UTC) and abbreviation in effect at
    /// the given UTC instant, under the TZ string's rules.
    ///
    /// - Returns: `(offset, abbreviation, isDST)`.
    public static func offset(at utc: Int64, in tz: POSTZString) -> (offset: Int, abbr: String, isDST: Bool) {
        // No DST part: the standard offset all year.
        guard tz.hasDaylight, let start = tz.start, let end = tz.end,
              let dstOffset = tz.daylightOffset, let dstName = tz.daylightName
        else {
            return (tz.standardOffset, tz.standardName, false)
        }

        // All-year DST (RFC 9636 §3.3.1): the DST offset is west of the
        // standard offset, and the rules span the whole year.
        if isAllYearDST(tz) {
            return (dstOffset, dstName, true)
        }

        let year = utcYear(utc)
        // The southern-hemisphere case: end < start in the calendar year,
        // so DST wraps the year boundary. Determine which side we are on.
        // The start transition's rule time is local standard time; the end
        // transition's is local daylight time.
        let startUTC = transitionUTC(year: year, rule: start, offset: tz.standardOffset)
        let endUTC = transitionUTC(year: year, rule: end, offset: dstOffset)

        if startUTC <= endUTC {
            // Northern hemisphere: DST between start and end.
            if utc >= startUTC && utc < endUTC {
                return (dstOffset, dstName, true)
            }
            return (tz.standardOffset, tz.standardName, false)
        } else {
            // Southern hemisphere: DST runs from this year's start (autumn)
            // through to the next year's end (spring), wrapping the year
            // boundary. An instant is in DST when it is on/after this year's
            // start OR before this year's end.
            if utc >= startUTC || utc < endUTC {
                return (dstOffset, dstName, true)
            }
            return (tz.standardOffset, tz.standardName, false)
        }
    }

    /// Whether the TZ string describes all-year DST (RFC 9636 §3.3.1): the
    /// DST offset is west of (less than) the standard offset, and the start
    /// rule is the beginning of the year with the end rule the end.
    static func isAllYearDST(_ tz: POSTZString) -> Bool {
        guard let dstOffset = tz.daylightOffset, let start = tz.start, let end = tz.end else {
            return false
        }
        // DST west of standard.
        guard dstOffset < tz.standardOffset else { return false }
        // Start is Jan 1 00:00 (zero-based day 0 at time 0) and end is
        // Dec 31 24:00 minus the difference (J365/23 or similar). The exact
        // shape: start == zeroBased(0) with time 0, end is the last day.
        if case .zeroBased(0) = start.kind, start.time == 0 {
            switch end.kind {
            case .julian(365), .zeroBased(365):
                return true
            default:
                return false
            }
        }
        return false
    }

    /// Every DST transition in the given UTC year: `(utcInstant, isDSTAfter)`
    /// in ascending order. An empty array when the string has no DST part.
    public static func transitions(inYear year: Int, tz: POSTZString) -> [(utc: Int64, isDST: Bool)] {
        guard tz.hasDaylight, let start = tz.start, let end = tz.end else { return [] }
        if isAllYearDST(tz) {
            // All-year DST: no transitions within the year (DST is always on).
            return []
        }
        var result: [(Int64, Bool)] = []
        // The start transition happens while standard time is in effect, so
        // its rule time is local STANDARD time. The end transition happens
        // while DST is in effect, so its rule time is local DAYLIGHT time.
        let startUTC = transitionUTC(year: year, rule: start, offset: tz.standardOffset)
        let endUTC = transitionUTC(year: year, rule: end, offset: tz.daylightOffset ?? tz.standardOffset)
        result.append((startUTC, true))   // DST starts
        result.append((endUTC, false))    // DST ends
        // For the southern hemisphere the start is in this year's autumn and
        // the end in the next year's spring; the instants above are still the
        // two transitions that bracket this calendar year.
        result.sort { $0.0 < $1.0 }
        return result
    }

    // MARK: - Calendar helpers (proleptic Gregorian, no Foundation calendar)

    /// The UTC year containing the given instant (approximate: good enough
    /// to pick the right year's rules; the transition search refines it).
    static func utcYear(_ utc: Int64) -> Int {
        // Days since epoch, then a civil-from-days conversion.
        let days = Int(floorDiv(utc, 86400))
        return yearFromDays(days)
    }

    /// The UTC instant of a rule's transition in the given year, given the
    /// offset in effect BEFORE the transition (the rule time is local time
    /// in that offset).
    static func transitionUTC(year: Int, rule: TZRule, offset: Int) -> Int64 {
        let localDay = dayOfRule(year: year, rule: rule)  // days since epoch
        let localSeconds = Int64(localDay) * 86400 + Int64(rule.time)
        // UTC = local - offset.
        return localSeconds - Int64(offset)
    }

    /// The day (days since epoch) of a rule in the given year.
    static func dayOfRule(year: Int, rule: TZRule) -> Int {
        switch rule.kind {
        case .julian(let n):
            // Jn: the nth day not counting leap days, n in 1..365. J1 = Jan 1.
            // In a leap year, days from Mar 1 onward shift by 1 (Feb 29 exists);
            // Jn counts no leap days, so J60 in a leap year is Mar 1 (doy 61).
            let isLeap = isLeapYear(year)
            var doy = n
            if isLeap && n >= 60 {
                doy = n + 1
            }
            return daysFromCivil(year, 1, doy)
        case .zeroBased(let n):
            // n: zero-based day from Jan 1 (leap days counted), 0..365.
            return daysFromCivil(year, 1, n + 1)
        case .monthWeekDay(let m, let w, let d):
            // Mm.w.d: month m, week w (1..5, 5 = last), day d (0 = Sunday).
            // Work in days-since-epoch throughout.
            let firstOfDay = daysFromCivil(year, m, dayOfYearOfFirstOfMonth(year: year, month: m))
            let firstWeekday = weekdayOf(firstOfDay)  // 0 = Sunday
            // The first day with weekday d on or after the first of the month.
            var target = firstOfDay + ((d - firstWeekday) + 7) % 7
            if w <= 4 {
                target += (w - 1) * 7
            } else {
                // w == 5: the last day with weekday d in the month. The last
                // day of the month is nextMonthFirst - 1; step back from it
                // to the nearest day with weekday d (0 steps if it already
                // matches).
                let nextYear = m == 12
                let nextMonthFirst = nextYear
                    ? daysFromCivil(year + 1, 1, 1)
                    : daysFromCivil(year, m + 1, dayOfYearOfFirstOfMonth(year: year, month: m + 1))
                let lastDay = nextMonthFirst - 1
                let lastDayWeekday = weekdayOf(lastDay)
                target = lastDay - ((lastDayWeekday - d) + 7) % 7
            }
            return target
        }
    }

    /// The day-of-year (1-based) of the first day of a month.
    static func dayOfYearOfFirstOfMonth(year: Int, month: Int) -> Int {
        let cumula = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
        var doy = cumula[month - 1] + 1
        if month > 2 && isLeapYear(year) { doy += 1 }
        return doy
    }

    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// Days since epoch (0 = 1970-01-01) from a civil date. Howard Hinnant's
    /// algorithm; the epoch is Thursday, so weekday 0 (Sunday) = (days+1)%7... 
    /// handled by weekdayOf.
    static func daysFromCivil(_ y: Int, _ m: Int, _ doy: Int) -> Int {
        // Convert day-of-year to a date, then to days.
        let (yy, mm, dd) = civilFromDayOfYear(y, doy)
        return daysFromCivilYMDD(yy, mm, dd)
    }

    static func civilFromDayOfYear(_ year: Int, _ doy: Int) -> (Int, Int, Int) {
        let leap = isLeapYear(year)
        let cumula = leap
            ? [0, 31, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335]
            : [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
        for m in stride(from: 12, through: 1, by: -1) {
            if doy > cumula[m - 1] {
                return (year, m, doy - cumula[m - 1])
            }
        }
        return (year, 1, doy)
    }

    static func daysFromCivilYMDD(_ y: Int, _ m: Int, _ d: Int) -> Int {
        // Days from 0000-03-01 (a pseudo-epoch that makes leap handling easy),
        // then adjust to the Unix epoch.
        let y2 = m <= 2 ? y - 1 : y
        let era = floorDiv(y2, 400)
        let yoe = y2 - era * 400  // [0, 399]
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146097 + doe - 719468
        return days
    }

    static func yearFromDays(_ days: Int) -> Int {
        // Approximate: 365.2425 days per year from the epoch.
        let era = floorDiv(days + 719468, 146097)
        let doe = days + 719468 - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = Int(yoe) + era * 400
        let doy = doe - (365 * Int(yoe) + Int(yoe) / 4 - Int(yoe) / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        _ = d
        _ = m
        return y + (m <= 2 ? 1 : 0)
    }

    /// Weekday of a day-since-epoch (0 = Sunday). 1970-01-01 was a Thursday.
    static func weekdayOf(_ days: Int) -> Int {
        // 1970-01-01 = Thursday = weekday 4 (Sun=0). 
        let w = (days + 4) % 7
        return w < 0 ? w + 7 : w
    }

    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }

    static func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }
}