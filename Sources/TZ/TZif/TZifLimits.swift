/// Limits on a TZif file, so a malformed or hostile file cannot make the
/// reader allocate without bound or spin (ROADMAP.md M5: "Limits on file
/// size, transition count, and abbreviation length, each with a test").
///
/// The reader checks these before it allocates or loops, so a file that
/// breaks one is an error with the offset and the rule, never a crash or a
/// hang.
public enum TZifLimits {
    /// The largest TZif file the reader accepts, in octets. The IANA database
    /// has no zone near this; it is headroom for a large site-specific file.
    public static let maxFileBytes = 16 * 1024 * 1024  // 16 MiB

    /// The largest number of transition times in one data block.
    public static let maxTransitions = 1_000_000

    /// The largest number of local time type records in one data block.
    public static let maxTypes = 1_000_000

    /// The largest number of leap-second records in one data block.
    public static let maxLeapSeconds = 100_000

    /// The largest number of octets in one data block's designations.
    public static let maxDesignationBytes = 1_000_000

    /// The largest length of one time zone abbreviation. RFC 9636 §4 says a
    /// designation is three to six characters; the reader allows a little
    /// headroom for a numeric offset string but rejects anything longer.
    public static let maxAbbreviationLength = 64

    /// Check a file's total size before reading it.
    public static func checkFileSize(_ bytes: Int) throws {
        guard bytes <= maxFileBytes else {
            throw TZifError(
                rule: "swift-tz limit",
                message: "file is \(bytes) octets, over the \(maxFileBytes) limit")
        }
    }

    /// Check a count field before allocating or looping over it.
    public static func checkCount(_ count: Int, maximum: Int, what: String) throws {
        guard count <= maximum else {
            throw TZifError(
                rule: "swift-tz limit",
                message: "\(what) is \(count), over the \(maximum) limit")
        }
    }
}