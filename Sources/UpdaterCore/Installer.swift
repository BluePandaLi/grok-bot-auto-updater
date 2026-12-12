import Foundation

enum Installer {
    static func installUpdate(
        downloadURL: String,
        newVersion initialVersion: String,
        stateDir: URL
    ) throws -> [String: Any] {
        var newVersion = initialVersion
        try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let tmpRoot = stateDir.appendingPathComponent("tmp")
        try FileManager.default.createDirectory(at: tmpRoot, withIntermediateDirectories: true)

        let current = try readAppVersion()
        try StatusStore.writeStatus(stateDir, patch: [
            "running": true,
            "lastResult": "installing",
            "lastMessage": "正在安装 \(newVersion)…",
            "feedVersion": newVersion,
            "installedVersion": current,
        ])

        let backup = try AppOps.backupApp(stateDir: stateDir, version: current)
        let workDir = tmpRoot.appendingPathComponent("grokbot-upd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        let zipPath = workDir.appendingPathComponent("update.zip")
        let extractDir = workDir.appendingPathComponent("extract")
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
        try FeedClient.downloadFile(urlString: downloadURL, dest: zipPath)
        UpdaterLog.info("Extracting zip")
        try runCommand(["unzip", "-q", zipPath.path, "-d", extractDir.path], timeout: 300)

        let newApp = try AppOps.findApp(in: extractDir)
        let extractedVer = try readAppVersion(appPath: newApp)
        if extractedVer != newVersion {
            UpdaterLog.warning(
                "Feed name \(newVersion) != extracted version \(extractedVer); using extracted"
            )
            newVersion = extractedVer
        }
        try AppOps.verifyApp(newApp)
        try AppOps.quitApp()

        do {
            try AppOps.replaceApp(with: newApp)
            try AppOps.verifyApp(Constants.appPath)
            let installed = try readAppVersion()
            if installed != newVersion {
                throw UpdaterError.message(
                    "Installed version \(installed) != expected \(newVersion)"
                )
            }
            try AppOps.launchApp()
            let status = AppOps.waitForStatus(expectedVersion: newVersion)
            UpdaterLog.info(
                "Post-update status: appVersion=\(status["appVersion"] ?? "nil") signedIn=\(status["signedIn"] ?? "nil")"
            )
            let reported = status["appVersion"] as? String ?? ""
            if reported != newVersion {
                throw UpdaterError.message(
                    "desktop-status appVersion is \(reported.isEmpty ? "nil" : reported), expected \(newVersion)"
                )
            }

            var result: [String: Any] = [
                "ok": true,
                "from": current,
                "to": newVersion,
                "backup": backup.path,
            ]
            if let signedIn = status["signedIn"] {
                result["signedIn"] = signedIn
            }
            let encoded = try JSONSerialization.data(
                withJSONObject: result,
                options: [.prettyPrinted, .sortedKeys]
            )
            var text = String(data: encoded, encoding: .utf8) ?? "{}"
            if !text.hasSuffix("\n") { text += "\n" }
            try text.write(
                to: stateDir.appendingPathComponent("last-success.json"),
                atomically: true,
                encoding: .utf8
            )
            return result
        } catch {
            UpdaterLog.error("Install failed; rolling back: \(error)")
            try? AppOps.quitApp(timeoutSec: 20)
            try AppOps.restoreBackup(backup)
            do {
                try AppOps.launchApp()
            } catch {
                UpdaterLog.error("Failed to relaunch after rollback: \(error)")
            }
            throw error
        }
    }

    static func refreshInstalledStatus(stateDir: URL) throws -> [String: Any] {
        let ver: String
        do {
            ver = try readAppVersion()
        } catch {
            let short = Messages.friendlyError(error)
            return try StatusStore.writeStatus(stateDir, patch: [
                "installedVersion": NSNull(),
                "lastResult": "error",
                "lastMessage": short == "失败" ? "无法读版本" : short,
                "lastError": short,
            ])
        }
        let desk = AppOps.readDesktopStatus()
        let botRunning = (try? AppOps.appRunning()) ?? false
        var patch: [String: Any] = [
            "installedVersion": ver,
            "running": false,
            "grokBotRunning": botRunning,
            "keepalivePaused": StatusStore.isKeepalivePaused(stateDir),
        ]
        if let signedIn = desk["signedIn"] {
            patch["signedIn"] = signedIn
        }
        return try StatusStore.writeStatus(stateDir, patch: patch)
    }
}
