import XCTest
@testable import UpdaterCore

final class CLITests: XCTestCase {
    func testParseHelp() throws {
        XCTAssertEqual(try UpdaterCLI.parseArgs(["--help"]), .help)
        XCTAssertEqual(try UpdaterCLI.parseArgs(["-h"]), .help)
    }

    func testParseEnsureRunningAndUnresponsive() throws {
        let result = try UpdaterCLI.parseArgs([
            "--ensure-running",
            "--unresponsive-sec", "120",
            "--verbose",
        ])
        guard case .options(let opts) = result else {
            return XCTFail("expected options")
        }
        XCTAssertTrue(opts.ensureRunning)
        XCTAssertEqual(opts.unresponsiveSec, 120)
        XCTAssertTrue(opts.verbose)
    }

    func testParsePausedAndKeepalive() throws {
        let result = try UpdaterCLI.parseArgs([
            "--set-paused", "true",
            "--set-keepalive", "false",
            "--check-only",
            "--ignore-pause",
        ])
        guard case .options(let opts) = result else {
            return XCTFail("expected options")
        }
        XCTAssertEqual(opts.setPaused, "true")
        XCTAssertEqual(opts.setKeepalive, "false")
        XCTAssertTrue(opts.checkOnly)
        XCTAssertTrue(opts.ignorePause)
    }

    func testParseStateAndLogDir() throws {
        let result = try UpdaterCLI.parseArgs([
            "--state-dir", "/tmp/gbu-state",
            "--log-dir", "/tmp/gbu-logs",
        ])
        guard case .options(let opts) = result else {
            return XCTFail("expected options")
        }
        XCTAssertEqual(opts.stateDir.path, "/tmp/gbu-state")
        XCTAssertEqual(opts.logDir.path, "/tmp/gbu-logs")
    }

    func testParseErrors() {
        XCTAssertThrowsError(try UpdaterCLI.parseArgs(["--set-paused"])) { err in
            XCTAssertTrue("\(err)".contains("true|false"))
        }
        XCTAssertThrowsError(try UpdaterCLI.parseArgs(["--unresponsive-sec", "0"])) { err in
            XCTAssertTrue("\(err)".contains("positive"))
        }
        XCTAssertThrowsError(try UpdaterCLI.parseArgs(["--nope"])) { err in
            XCTAssertTrue("\(err)".contains("unknown"))
        }
    }
}
