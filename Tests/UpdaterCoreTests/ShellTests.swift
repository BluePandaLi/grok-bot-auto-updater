import XCTest
@testable import UpdaterCore

final class ShellTests: XCTestCase {
    func testRunCommandEcho() throws {
        let result = try runCommand(["/bin/echo", "hello-gbu"])
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.stdout.contains("hello-gbu"))
    }

    func testRunCommandResolvesPath() throws {
        // "echo" should resolve via PATH /usr/bin
        let result = try runCommand(["echo", "path-ok"])
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.stdout.contains("path-ok"))
    }

    func testRunCommandFailure() {
        XCTAssertThrowsError(try runCommand(["/usr/bin/false"]))
    }
}
