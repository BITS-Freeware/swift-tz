import XCTest

@testable import TZ

final class TZTests: XCTestCase {
    func testPackageBuilds() {
        XCTAssertEqual(TZ.version, "0.1.0-dev")
    }
}