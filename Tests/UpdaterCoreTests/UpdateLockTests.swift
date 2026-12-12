import XCTest
@testable import UpdaterCore

final class UpdateLockTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gbu-lock-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testAcquireAndRelease() throws {
        let lock = UpdateLock(stateDir: tempDir)
        XCTAssertTrue(try lock.acquire(blocking: false))
        lock.release()
        XCTAssertTrue(try lock.acquire(blocking: false))
        lock.release()
    }

    func testNonBlockingConflictViaSubprocess() throws {
        let lock = UpdateLock(stateDir: tempDir)
        XCTAssertTrue(try lock.acquire(blocking: false))
        defer { lock.release() }

        // Hold lock in parent; child tries non-blocking acquire via flock helper.
        let lockPath = tempDir.appendingPathComponent(Constants.lockName).path // keeper.lock
        let script = """
        import fcntl, os, sys
        fd = os.open(sys.argv[1], os.O_RDWR)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            sys.exit(3)
        sys.exit(0)
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        proc.arguments = ["-c", script, lockPath]
        try proc.run()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 3, "child should fail to acquire held lock")
    }
}
