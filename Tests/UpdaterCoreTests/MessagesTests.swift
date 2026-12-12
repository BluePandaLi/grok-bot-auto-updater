import XCTest
@testable import UpdaterCore

final class MessagesTests: XCTestCase {
    func testShortPhraseKnownStates() {
        XCTAssertEqual(Messages.shortPhrase("已是最新"), "已是最新")
        XCTAssertEqual(Messages.shortPhrase("发现新版本 1.11.2"), "有更新 1.11.2")
        XCTAssertEqual(Messages.shortPhrase("已更新到 1.11.2"), "已更新到 1.11.2")
        XCTAssertEqual(Messages.shortPhrase("写入冲突，稍后再试"), "写入冲突，稍后再试")
    }

    func testShortPhraseStripsPrefixes() {
        XCTAssertEqual(Messages.shortPhrase("失败: 写入冲突，稍后再试"), "写入冲突，稍后再试")
        XCTAssertEqual(Messages.shortPhrase("检查结果：已是最新"), "已是最新")
    }

    func testShortPhraseSanitizesNSErrorDump() {
        let dump = #"失败: Error Domain=NSCocoaErrorDomain Code=516 "File exists""#
        XCTAssertEqual(Messages.shortPhrase(dump), "写入冲突，稍后再试")
    }

    func testFriendlyErrorFileExists() {
        let err = NSError(
            domain: NSCocoaErrorDomain,
            code: 516,
            userInfo: [NSLocalizedDescriptionKey: "File exists"]
        )
        XCTAssertEqual(Messages.friendlyError(err), "写入冲突，稍后再试")
    }

    func testCheckResultLabel() {
        XCTAssertEqual(
            Messages.checkResultLabel(result: "up_to_date", message: "已是最新"),
            "检查结果：已是最新"
        )
        XCTAssertEqual(
            Messages.checkResultLabel(result: "error", message: "写入冲突，稍后再试"),
            "检查结果：写入冲突，稍后再试"
        )
        XCTAssertEqual(
            Messages.checkResultLabel(result: "error", message: "Error Domain=NSCocoaErrorDomain Code=516 File exists"),
            "检查结果：写入冲突，稍后再试"
        )
    }

    func testTruncate() {
        XCTAssertEqual(Messages.truncate("abcdef", maxLen: 4), "abc…")
        XCTAssertEqual(Messages.truncate("abc", maxLen: 10), "abc")
    }
}
