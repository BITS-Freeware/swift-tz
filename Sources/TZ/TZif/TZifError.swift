/// A TZif file error: the offset in the file and the rule it breaks
/// (RFC 9636), never a crash or a hang.
public struct TZifError: Error, CustomStringConvertible, Equatable {
    /// The byte offset in the file where the problem was found, or nil if
    /// the problem is with the file as a whole (e.g. wrong length).
    public let offset: Int?
    /// The RFC 9636 section or rule the data breaks.
    public let rule: String
    /// A human-readable description.
    public let message: String

    public init(offset: Int? = nil, rule: String, message: String) {
        self.offset = offset
        self.rule = rule
        self.message = message
    }

    public var description: String {
        if let offset {
            return "TZif error at offset \(offset) (\(rule)): \(message)"
        }
        return "TZif error (\(rule)): \(message)"
    }
}