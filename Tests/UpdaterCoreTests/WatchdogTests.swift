import XCTest
@testable import UpdaterCore

final class WatchdogTests: XCTestCase {
    func testDecideActionHealthy() {
        XCTAssertEqual(
            Watchdog.decideAction(running: true, pidMismatch: false),
            .healthy
        )
    }

    func testDecideActionNotRunning() {
        XCTAssertEqual(
            Watchdog.decideAction(running: false, pidMismatch: false),
            .relaunch(reason: "not_running")
        )
    }

    func testDecideActionIdleProcessStaysUp() {
        XCTAssertEqual(
            Watchdog.decideAction(running: true, pidMismatch: false),
            .healthy
        )
    }

    func testDecideActionPidMismatch() {
        XCTAssertEqual(
            Watchdog.decideAction(running: true, pidMismatch: true),
            .relaunch(reason: "pid_mismatch")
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
