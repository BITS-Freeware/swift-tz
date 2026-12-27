/// Parse a POSIX TZ string (RFC 9636 §3.3 and its extensions).
///
/// The parser is a hand-written recursive descent over the string. It
/// follows the POSIX §8.3 grammar as extended by RFC 9636 §3.3.2:
///
/// - abbreviations are three or more alphanumerics, or a quoted "<...>"
///   sequence of any characters except ">";
/// - the offset hours range from -167 to 167 (the RFC extension), and the
///   offset is positive east of Greenwich (POSIX sign);
/// - the DST start/end rules are Jn, n, or Mm.w.d with an optional
///   local time;
/// - all-year DST (RFC 9636 §3.3.1) is represented by a DST offset west of
///   the standard offset with start Jan 1 and end Dec 31; the evaluator
///   recognises that shape.
public enum POSTZParser {
    /// Parse a TZ string. Returns nil when the string is empty (the footer
    /// of a file with no known future transitions) or malformed.
    public static func parse(_ string: String) -> POSTZString? {
        var p = Parser(string)
        guard let result = p.parseTZString() else { return nil }
        guard p.atEnd else { return nil }  // trailing garbage
        return result
    }
}

// MARK: - The recursive descent parser

private struct Parser {
    let chars: [Character]
    var pos: Int = 0

    init(_ s: String) {
        chars = Array(s)
    }

    var atEnd: Bool { pos >= chars.count }

    private mutating func peek() -> Character? {
        pos < chars.count ? chars[pos] : nil
    }

    @discardableResult
    private mutating func advance() -> Character? {
        guard pos < chars.count else { return nil }
        defer { pos += 1 }
        return chars[pos]
    }

    /// TZ string := std offset [dst offset [,start[/time][,end[/time]]]]
    ///
    /// After the standard offset, if the string continues it is the DST
    /// name (no separator); the comma introduces the start rule. A string
    /// with no DST part is just "std offset".
    mutating func parseTZString() -> POSTZString? {
        guard let stdName = parseName(), let stdOffset = parseOffset() else {
            return nil
        }
        // No DST part: the string ends after the standard offset.
        if atEnd {
            return POSTZString(
                standardName: stdName, standardOffset: stdOffset,
                daylightName: nil, daylightOffset: nil, start: nil, end: nil)
        }
        // DST part: name, optional offset, then ",start,end". POSIX allows
        // omitting the dst offset, which defaults to the standard offset
        // plus one hour ("EST5EDT,M3.2.0,M11.1.0" → EDT = EST + 1h).
        guard let dstName = parseName() else {
            return nil
        }
        let dstOffset: Int
        if peek() == "," {
            // No dst offset: default to std + 1 hour.
            dstOffset = stdOffset + 3600
        } else if let o = parseOffset() {
            dstOffset = o
        } else {
            return nil
        }
        guard peek() == "," else { return nil }
        advance()  // consume ','
        guard let start = parseRule() else { return nil }
        guard peek() == "," else { return nil }
        advance()  // consume ','
        guard let end = parseRule() else { return nil }
        return POSTZString(
            standardName: stdName, standardOffset: stdOffset,
            daylightName: dstName, daylightOffset: dstOffset, start: start, end: end)
    }

    /// A name: three or more alphanumerics, or "<...>" (any chars except ">").
    ///
    /// An unquoted name stops at the first character that is not a letter;
    /// digits after the first letter belong to the offset, not the name
    /// ("HST10" is the name "HST" with offset 10, not the name "HST10").
    /// POSIX allows a name of three or more letters; a two-letter name is
    /// rejected. (Real zones use three or more.)
    mutating func parseName() -> String? {
        if peek() == "<" {
            advance()  // consume '<'
            var name = ""
            while let c = advance(), c != ">" {
                name.append(c)
            }
            guard name.count >= 1 else { return nil }
            return name
        }
        var name = ""
        // The first character must be a letter; subsequent letters extend
        // the name. A digit ends the name (it starts the offset).
        guard let first = peek(), first.isLetter else { return nil }
        name.append(first)
        advance()
        while let c = peek(), c.isLetter {
            name.append(c)
            advance()
        }
        guard name.count >= 3 else { return nil }
        return name
    }

    /// An offset: [+-]hh[:mm[:ss]], hours -167..167 (RFC 9636 §3.3.2).
    /// POSIX writes the offset as the hours WEST of Greenwich (a positive
    /// number means west), the opposite of "seconds added to UTC". This
    /// parser stores the seconds ADDED to UTC (positive east), so it negates
    /// the POSIX value: "HST10" (10h west) becomes -36000.
    /// Returns the seconds to ADD to UTC.
    mutating func parseOffset() -> Int? {
        var sign = 1
        if let c = peek(), c == "-" || c == "+" {
            // A '-' in the string means EAST (the POSIX inverse); a '+' or
            // bare number means WEST. Track the string sign, then negate.
            sign = c == "-" ? -1 : 1
            advance()
        }
        // The hour part is 1 or 2 digits in POSIX, but the RFC extension
        // allows up to 3 (hours to 167). Read up to 3, but a leading two-
        // digit hour followed by ':' or end is the common case.
        guard let hh = parseNumber(maxDigits: 3) else { return nil }
        guard hh >= 0 && hh <= 167 else { return nil }  // RFC extension range
        var seconds = hh * 3600
        if peek() == ":" {
            advance()
            guard let mm = parseNumber(maxDigits: 2), mm < 60 else { return nil }
            seconds += mm * 60
            if peek() == ":" {
                advance()
                guard let ss = parseNumber(maxDigits: 2), ss < 60 else { return nil }
                seconds += ss
            }
        }
        // Negate: POSIX west-positive becomes UTC-add east-positive.
        return -sign * seconds
    }

    /// A run of one to `maxDigits` decimal digits.
    mutating func parseNumber(maxDigits: Int) -> Int? {
        var n = 0
        var digits = 0
        while let c = peek(), c.isNumber, digits < maxDigits {
            n = n * 10 + Int(String(c))!
            advance()
            digits += 1
        }
        guard digits > 0 else { return nil }
        return n
    }

    /// A DST start/end rule: Jn | n | Mm.w.d, with optional /time.
    mutating func parseRule() -> TZRule? {
        guard let c = peek() else { return nil }
        let kind: TZRule.Kind
        if c == "J" {
            advance()
            guard let n = parseNumber(maxDigits: 3), n >= 1 && n <= 365 else { return nil }
            kind = .julian(n)
        } else if c == "M" || c == "m" {
            advance()
            guard let m = parseNumber(maxDigits: 2), m >= 1 && m <= 12 else { return nil }
            guard peek() == "." else { return nil }
            advance()
            guard let w = parseNumber(maxDigits: 1), w >= 1 && w <= 5 else { return nil }
            guard peek() == "." else { return nil }
            advance()
            guard let d = parseNumber(maxDigits: 1), d >= 0 && d <= 6 else { return nil }
            kind = .monthWeekDay(m, w, d)
        } else if c.isNumber {
            guard let n = parseNumber(maxDigits: 3), n >= 0 && n <= 365 else { return nil }
            kind = .zeroBased(n)
        } else {
            return nil
        }
        // Optional /time. The RFC 9636 §3.3.2 extension allows a signed
        // hour (e.g. "/-2" = 02:00 the day BEFORE the rule's day), so the
        // time may be negative and its hour ranges over the same -167..167
        // as an offset.
        var time = 7200  // default 02:00:00
        if peek() == "/" {
            advance()
            var tsign = 1
            if let sc = peek(), sc == "-" || sc == "+" {
                tsign = sc == "-" ? -1 : 1
                advance()
            }
            guard let h = parseNumber(maxDigits: 3), abs(h) <= 167 else { return nil }
            var t = h * 3600
            if peek() == ":" {
                advance()
                guard let m = parseNumber(maxDigits: 2), m < 60 else { return nil }
                t += m * 60
                if peek() == ":" {
                    advance()
                    guard let s = parseNumber(maxDigits: 2), s < 60 else { return nil }
                    t += s
                }
            }
            time = tsign * t
        }
        return TZRule(kind: kind, time: time)
    }
}