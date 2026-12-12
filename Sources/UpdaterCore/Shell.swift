import Foundation

struct CommandResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

private func resolveExecutable(_ name: String) -> String {
    if name.hasPrefix("/") {
        return name
    }
    let pathDirs = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        .split(separator: ":")
        .map(String.init)
    let search = pathDirs + ["/usr/bin", "/bin", "/usr/sbin", "/sbin", "/usr/libexec"]
    for dir in search {
        let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name).path
        if FileManager.default.isExecutableFile(atPath: candidate) {
            return candidate
        }
    }
    return name
}

@discardableResult
func runCommand(
    _ args: [String],
    check: Bool = true,
    timeout: TimeInterval? = nil
) throws -> CommandResult {
    guard !args.isEmpty else {
        throw UpdaterError.message("Empty command")
    }
    let executable = resolveExecutable(args[0])
    let display = ([executable] + Array(args.dropFirst())).joined(separator: " ")
    UpdaterLog.debug("run: \(display)")

    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = Array(args.dropFirst())
    var env = ProcessInfo.processInfo.environment
    if env["PATH"] == nil || env["PATH"]!.isEmpty {
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
    }
    process.environment = env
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
                throw UpdaterError.message("Command timed out: \(display)")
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
            "Command failed (\(result.exitCode)): \(display)\(detail.isEmpty ? "" : " — \(detail)")"
        )
    }
    return result
}
