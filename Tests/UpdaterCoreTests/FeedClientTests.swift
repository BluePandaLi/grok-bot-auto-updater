import XCTest
@testable import UpdaterCore

final class FeedClientTests: XCTestCase {
    func testFeedURL() {
        let url = FeedClient.feedURL(for: "1.11.1")
        XCTAssertEqual(
            url?.absoluteString,
            "https://api2.cursor.sh/updates/api/update/darwin-arm64/sand/1.11.1/stable"
        )
    }

    func testParseFeedEmpty() throws {
        XCTAssertNil(try FeedClient.parseFeedPayload(Data(), httpStatus: 204))
        XCTAssertNil(try FeedClient.parseFeedPayload(Data(), httpStatus: 404))
        XCTAssertNil(try FeedClient.parseFeedPayload(Data(), httpStatus: 200))
    }

    func testParseFeedValid() throws {
        let json = #"{"name":"1.11.2","url":"https://example.com/a.zip"}"#.data(using: .utf8)!
        let info = try FeedClient.parseFeedPayload(json, httpStatus: 200)
        XCTAssertEqual(info?.name, "1.11.2")
        XCTAssertEqual(info?.url, "https://example.com/a.zip")
    }

    func testParseFeedMissingFields() throws {
        let json = #"{"name":"1.11.2"}"#.data(using: .utf8)!
        XCTAssertNil(try FeedClient.parseFeedPayload(json, httpStatus: 200))
    }

    func testParseFeedHTTPError() {
        XCTAssertThrowsError(try FeedClient.parseFeedPayload(Data([1]), httpStatus: 500))
    }
}
