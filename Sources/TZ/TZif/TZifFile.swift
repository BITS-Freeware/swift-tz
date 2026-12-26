/// A parsed TZif file (RFC 9636): the version 1 block, the version 2+
/// block, and the footer's POSIX TZ string.
///
/// Version 1 files carry only the version 1 block. Version 2+ files carry
/// a version 1 block (often a placeholder), a version 2+ block, and a
/// footer. Readers use the version 2+ block and footer when present; the
/// version 1 block is kept for diagnostics and for version-1-only files.
public struct TZifFile: Sendable {
    /// The file's format version: 1, 2, 3, or 4.
    public let version: Int
    /// The version 1 data block (always present).
    public let version1: TZifDataBlock
    /// The version 2+ data block (nil for version 1 files).
    public let version2: TZifDataBlock?
    /// The footer's POSIX TZ string (nil for version 1 files; empty when
    /// the footer string is empty).
    public let tzString: String?

    public init(
        version: Int,
        version1: TZifDataBlock,
        version2: TZifDataBlock?,
        tzString: String?
    ) {
        self.version = version
        self.version1 = version1
        self.version2 = version2
        self.tzString = tzString
    }

    /// The data block a reader should use: the version 2+ block when the
    /// file has one, otherwise the version 1 block.
    public var effective: TZifDataBlock {
        version2 ?? version1
    }
}