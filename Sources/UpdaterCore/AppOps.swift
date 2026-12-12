import Foundation

enum AppOps {
    static func findApp(in root: URL) throws -> URL {
        let direct = root.appendingPathComponent("Grok Bot.app")
        if FileManager.default.fileExists(atPath: direct.path) {
            return direct
        }
        let matches = try collectApps(named: "Grok Bot.app", under: root)
        guard let first = matches.sorted(by: { $0.pathComponents.count < $1.pathComponents.count }).first else {
            throw UpdaterError.message("Downloaded zip did not contain Grok Bot.app")
        }
        return first
    }

    private static func collectApps(named name: String, under root: URL) throws -> [URL] {
        var results: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return results }
        for case let url as URL in enumerator {
            if url.lastPathComponent == name {
                results.append(url)
                enumerator.skipDescendants()
            }
        }
        return results
    }

    static func codesignInfo(_ appPath: URL) throws -> [String: String] {
        let cp = try runCommand(
            ["codesign", "-dv", "--verbose=2", appPath.path],
            check: false
        )
        let text = cp.stderr + "\n" + cp.stdout
        var info: [String: String] = [:]
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let s = String(line)
            if s.hasPrefix("Identifier=") {
                info["identifier"] = String(s.dropFirst("Identifier=".count)).trimmingCharacters(in: .whitespaces)
            } else if s.hasPrefix("TeamIdentifier=") {
                info["team"] = String(s.dropFirst("TeamIdentifier=".count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return info
    }

    static func verifyApp(_ appPath: URL) throws {
        UpdaterLog.info("Verifying signature of \(appPath.path)")
        try runCommand(
            ["codesign", "--verify", "--deep", "--strict", appPath.path],
            timeout: 120
        )
        let info = try codesignInfo(appPath)
        if info["identifier"] != Constants.bundleID {
            throw UpdaterError.message(
                "Bundle id mismatch: got \(info["identifier"] ?? "nil"), want \(Constants.bundleID)"
            )
        }
        if info["team"] != Constants.teamID {
            throw UpdaterError.message(
                "TeamIdentifier mismatch: got \(info["team"] ?? "nil"), want \(Constants.teamID)"
            )
        }
        let sp = try runCommand(
            ["spctl", "--assess", "--type", "execute", "-v", appPath.path],
            check: false,
            timeout: 120
        )
        let spText = (sp.stderr + "\n" + sp.stdout).trimmingCharacters(in: .whitespacesAndNewlines)
        if sp.exitCode != 0 {
            throw UpdaterError.message("Gatekeeper assessment failed: \(spText)")
        }
        UpdaterLog.info(
            "Signature OK (team=\(Constants.teamID), id=\(Constants.bundleID)); Gatekeeper: \(spText.replacingOccurrences(of: "\n", with: " | "))"
        )
    }

    static func appRunning() throws -> Bool {
        let cp = try runCommand(
            ["pgrep", "-f", "/Applications/Grok Bot.app/Contents/MacOS/Grok Bot"],
            check: false
        )
        return cp.exitCode == 0 && !cp.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func quitApp(timeoutSec: TimeInterval = 45) throws {
        if try !appRunning() {
            UpdaterLog.info("Grok Bot is not running")
            return
        }
        UpdaterLog.info("Quitting Grok Bot gracefully")
        _ = try runCommand(
            ["osascript", "-e", "tell application \"Grok Bot\" to quit"],
            check: false,
            timeout: 30
        )
        let deadline = Date().addingTimeInterval(timeoutSec)
        while Date() < deadline {
            if try !appRunning() {
                UpdaterLog.info("Grok Bot quit")
                return
            }
            Thread.sleep(forTimeInterval: 1)
        }
        UpdaterLog.warning("Graceful quit timed out; sending SIGTERM")
        _ = try runCommand(
            [
                "pkill",
                "-TERM",
                "-f",
                "/Applications/Grok Bot.app/Contents/MacOS/Grok Bot",
            ],
            check: false
        )
        let hardDeadline = Date().addingTimeInterval(15)
        while Date() < hardDeadline {
            if try !appRunning() {
                UpdaterLog.info("Grok Bot terminated")
                return
            }
            Thread.sleep(forTimeInterval: 1)
        }
        throw UpdaterError.message("Could not quit Grok Bot")
    }

    static func launchApp() throws {
        UpdaterLog.info("Launching Grok Bot")
        try runCommand(["open", "-a", Constants.appPath.path])
    }

    /// Hard-stop for unresponsive processes (SIGTERM then SIGKILL).
    static func forceQuitApp(timeoutSec: TimeInterval = 20) throws {
        if try !appRunning() {
            return
        }
        UpdaterLog.warning("Force-quitting Grok Bot")
        _ = try runCommand(
            [
                "pkill",
                "-TERM",
                "-f",
                "/Applications/Grok Bot.app/Contents/MacOS/Grok Bot",
            ],
            check: false
        )
        let deadline = Date().addingTimeInterval(timeoutSec)
        while Date() < deadline {
            if try !appRunning() {
                UpdaterLog.info("Grok Bot terminated")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        _ = try runCommand(
            [
                "pkill",
                "-KILL",
                "-f",
                "/Applications/Grok Bot.app/Contents/MacOS/Grok Bot",
            ],
            check: false
        )
        Thread.sleep(forTimeInterval: 1)
        if try appRunning() {
            throw UpdaterError.message("Could not force-quit Grok Bot")
        }
    }

    static func readDesktopStatus() -> [String: Any] {
        let path = Constants.desktopStatusPath
        guard FileManager.default.fileExists(atPath: path.path),
              let data = try? Data(contentsOf: path),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        var safe: [String: Any] = [:]
        for k in ["appVersion", "signedIn", "pid", "startedAtMs", "version"] {
            if let v = obj[k] { safe[k] = v }
        }
        return safe
    }

    static func waitForStatus(expectedVersion: String, timeoutSec: TimeInterval = 120) -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeoutSec)
        var last: [String: Any] = [:]
        while Date() < deadline {
            last = readDesktopStatus()
            let ver = last["appVersion"] as? String ?? ""
            if ver == expectedVersion, last["signedIn"] as? Bool == true {
                return last
            }
            Thread.sleep(forTimeInterval: 2)
        }
        return last
    }

    static func backupApp(stateDir: URL, version: String) throws -> URL {
        let backups = stateDir.appendingPathComponent("backups")
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = df.string(from: Date())
        let dest = backups.appendingPathComponent("Grok Bot.app.\(version).\(stamp).bak")
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        UpdaterLog.info("Backing up current app to \(dest.path)")
        try FileManager.default.copyItem(at: Constants.appPath, to: dest)

        let existing = try FileManager.default.contentsOfDirectory(
            at: backups,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.lastPathComponent.hasPrefix("Grok Bot.app.") && $0.pathExtension == "bak" }
        .sorted {
            let d0 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let d1 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return d0 > d1
        }
        for old in existing.dropFirst(3) {
            UpdaterLog.info("Removing old backup \(old.lastPathComponent)")
            try? FileManager.default.removeItem(at: old)
        }
        return dest
    }

    static func replaceApp(with newApp: URL) throws {
        UpdaterLog.info("Replacing \(Constants.appPath.path)")
        if FileManager.default.fileExists(atPath: Constants.appPath.path) {
            try FileManager.default.removeItem(at: Constants.appPath)
        }
        try FileManager.default.copyItem(at: newApp, to: Constants.appPath)
        _ = try runCommand(
            ["xattr", "-dr", "com.apple.quarantine", Constants.appPath.path],
            check: false
        )
    }

    static func restoreBackup(_ backup: URL) throws {
        UpdaterLog.error("Restoring backup from \(backup.path)")
        if FileManager.default.fileExists(atPath: Constants.appPath.path) {
            try FileManager.default.removeItem(at: Constants.appPath)
        }
        try FileManager.default.copyItem(at: backup, to: Constants.appPath)
        _ = try runCommand(
            ["xattr", "-dr", "com.apple.quarantine", Constants.appPath.path],
            check: false
        )
    }
}
