// TZData — the bundled IANA time zone database as a package resource.
// M0 placeholder: the loader lands in M3. This keeps the package building
// so the data, scripts, and CI can be verified first.
import Foundation

public enum TZData {
    /// The bundle this library's resources live in.
    public static let bundle: Bundle = .module
}