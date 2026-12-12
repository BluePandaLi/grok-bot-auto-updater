import XCTest
@testable import UpdaterCore

final class VersionTests: XCTestCase {
    func testParseVersionBasic() {
        XCTAssertEqual(parseVersion("1.11.2"), [1, 11, 2])
        XCTAssertEqual(parseVersion("1.0"), [1, 0])
        XCTAssertEqual(parseVersion(""), [0])
    }

    func testParseVersionStripsSuffix() {
        XCTAssertEqual(parseVersion("1.11.2-beta"), [1, 11, 2])
        XCTAssertEqual(parseVersion("2.0rc1"), [2, 0])
    }

    func testVersionNewer() {
        XCTAssertTrue(versionNewer("1.11.2", "1.11.1"))
        XCTAssertTrue(versionNewer("2.0.0", "1.99.9"))
        XCTAssertFalse(versionNewer("1.11.1", "1.11.2"))
        XCTAssertFalse(versionNewer("1.11.1", "1.11.1"))
    }

    func testUnevenComponentLength() {
        XCTAssertTrue(versionNewer("1.11.1", "1.11"))
        XCTAssertFalse(versionNewer("1.11", "1.11.1"))
    }
}
