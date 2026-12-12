import XCTest
@testable import UpdaterCore

final class WatchdogTests: XCTestCase {
    func testDecideActionHealthy() {
        XCTAssertEqual(
            Watchdog.decideAction(running: true, stale: false, pidMismatch: false),
            .healthy
        )
    }

    func testDecideActionNotRunning() {
        XCTAssertEqual(
            Watchdog.decideAction(running: false, stale: false, pidMismatch: false),
            .relaunch(reason: "not_running")
        )
    }

    func testDecideActionUnresponsive() {
        XCTAssertEqual(
            Watchdog.decideAction(running: true, stale: true, pidMismatch: false),
            .relaunch(reason: "unresponsive")
        )
    }

    func testDecideActionPidMismatch() {
        XCTAssertEqual(
            Watchdog.decideAction(running: true, stale: false, pidMismatch: true),
            .relaunch(reason: "pid_mismatch")
        )
    }

    func testModificationStale() {
        let now = Date()
        XCTAssertFalse(Watchdog.isModificationStale(mtime: nil, now: now, olderThan: 600))
        XCTAssertFalse(
            Watchdog.isModificationStale(mtime: now.addingTimeInterval(-100), now: now, olderThan: 600)
        )
        XCTAssertTrue(
            Watchdog.isModificationStale(mtime: now.addingTimeInterval(-700), now: now, olderThan: 600)
        )
    }

    func testCanRelaunchCooldown() {
        let now = Date()
        XCTAssertTrue(Watchdog.canRelaunch(lastRelaunchAt: nil, now: now, cooldown: 90))
        XCTAssertFalse(
            Watchdog.canRelaunch(lastRelaunchAt: now.addingTimeInterval(-30), now: now, cooldown: 90)
        )
        XCTAssertTrue(
            Watchdog.canRelaunch(lastRelaunchAt: now.addingTimeInterval(-120), now: now, cooldown: 90)
        )
    }

    func testParsePid() {
        XCTAssertEqual(Watchdog.parsePid(12345), 12345)
        XCTAssertEqual(Watchdog.parsePid(NSNumber(value: 99)), 99)
        XCTAssertEqual(Watchdog.parsePid("42"), 42)
        XCTAssertNil(Watchdog.parsePid(nil))
        XCTAssertNil(Watchdog.parsePid("nope"))
    }

    func testPidExistsSelf() {
        XCTAssertTrue(Watchdog.pidExists(getpid()))
        XCTAssertFalse(Watchdog.pidExists(0))
        XCTAssertFalse(Watchdog.pidExists(-1))
    }

    func testParseISO() {
        XCTAssertNotNil(Watchdog.parseISO("2026-12-12T22:55:00+08:00"))
    }
}
