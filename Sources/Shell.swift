import Foundation

struct CommandResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

@discardableResult
func runCommand(
    _ args: [String],
    check: Bool = true,
    timeout: TimeInterval? = nil
) throws -> CommandResult {
    UpdaterLog.debug("run: \(args.joined(separator: " "))")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: args[0])
    process.arguments = Array(args.dropFirst())
    let outPipe = Pipe()
    let errPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = errPipe

    try process.run()

    if let timeout {
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning {
            if Date() > deadline {
                process.terminate()
                throw UpdaterError.message("Command timed out: \(args.joined(separator: " "))")
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
    } else {
        process.waitUntilExit()
    }

    let stdout = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let result = CommandResult(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
    if check && result.exitCode != 0 {
        let detail = (stderr.isEmpty ? stdout : stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        throw UpdaterError.message(
            "Command failed (\(result.exitCode)): \(args.joined(separator: " "))\(detail.isEmpty ? "" : " — \(detail)")"
        )
    }
    return result
}
