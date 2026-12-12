import XCTest
@testable import UpdaterCore

final class StatusStoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gbu-status-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testPauseFlag() throws {
        XCTAssertFalse(StatusStore.isPaused(tempDir))
        try StatusStore.setPaused(tempDir, paused: true)
        XCTAssertTrue(StatusStore.isPaused(tempDir))
        XCTAssertTrue(StatusStore.loadStatus(tempDir)["paused"] as? Bool == true)
        try StatusStore.setPaused(tempDir, paused: false)
        XCTAssertFalse(StatusStore.isPaused(tempDir))
    }

    func testKeepalivePauseFlag() throws {
        XCTAssertFalse(StatusStore.isKeepalivePaused(tempDir))
        try StatusStore.setKeepalivePaused(tempDir, paused: true)
        XCTAssertTrue(StatusStore.isKeepalivePaused(tempDir))
        try StatusStore.setKeepalivePaused(tempDir, paused: false)
        XCTAssertFalse(StatusStore.isKeepalivePaused(tempDir))
    }

    func testWriteAndLoadStatus() throws {
        _ = try StatusStore.writeStatus(tempDir, patch: [
            "lastResult": "up_to_date",
            "lastMessage": "已是最新",
        ])
        let loaded = StatusStore.loadStatus(tempDir)
        XCTAssertEqual(loaded["lastResult"] as? String, "up_to_date")
        XCTAssertEqual(loaded["lastMessage"] as? String, "已是最新")
        XCTAssertNotNil(loaded["updatedAt"] as? String)
    }

    func testStatusWriteUsesUniqueTempFiles() throws {
        // Concurrent-ish sequential writes should not throw File exists.
        for i in 0..<20 {
            _ = try StatusStore.writeStatus(tempDir, patch: [
                "lastMessage": "msg-\(i)",
                "seq": i,
            ])
        }
        let loaded = StatusStore.loadStatus(tempDir)
        XCTAssertEqual(loaded["lastMessage"] as? String, "msg-19")
    }
}
