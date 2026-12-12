import Foundation

enum KeepaliveAction: Equatable {
    case healthy
    case relaunch(reason: String)
}

enum Watchdog {
    /// Pure decision used by keepalive (unit-tested).
    static func decideAction(running: Bool, stale: Bool, pidMismatch: Bool) -> KeepaliveAction {
        if running, !stale, !pidMismatch {
            return .healthy
        }
        if !running { return .relaunch(reason: "not_running") }
        if pidMismatch { return .relaunch(reason: "pid_mismatch") }
        return .relaunch(reason: "unresponsive")
    }

    static func isModificationStale(mtime: Date?, now: Date = Date(), olderThan sec: TimeInterval) -> Bool {
        guard let mtime else { return false }
        return now.timeIntervalSince(mtime) > sec
    }

    static func pidExists(_ pid: Int32) -> Bool {
        guard pid > 0 else { return false }
        return kill(pid, 0) == 0
    }

    static func canRelaunch(lastRelaunchAt: Date?, now: Date = Date(), cooldown: TimeInterval = Constants.relaunchCooldownSec) -> Bool {
        guard let lastRelaunchAt else { return true }
        return now.timeIntervalSince(lastRelaunchAt) >= cooldown
    }

    /// Ensure Grok Bot is running and responsive; relaunch if needed.
    @discardableResult
    static func ensureRunning(
        stateDir: URL,
        unresponsiveSec: TimeInterval = Constants.defaultUnresponsiveSec
    ) throws -> [String: Any] {
        if StatusStore.isKeepalivePaused(stateDir) {
            let msg = "保活已暂停，跳过"
            UpdaterLog.info(msg)
            try StatusStore.writeStatus(stateDir, patch: [
                "keepalivePaused": true,
                "lastKeepaliveAt": nowISO(),
                "lastKeepaliveResult": "paused",
                "lastKeepaliveMessage": msg,
            ])
            return [
                "ok": true,
                "action": "skipped",
                "reason": "paused",
                "message": msg,
            ]
        }

        // Don't fight an in-progress update / install.
        let lock = UpdateLock(stateDir: stateDir)
        guard try lock.acquire(blocking: false) else {
            let msg = "更新进程占用中，跳过保活"
            UpdaterLog.info(msg)
            try StatusStore.writeStatus(stateDir, patch: [
                "lastKeepaliveAt": nowISO(),
                "lastKeepaliveResult": "busy",
                "lastKeepaliveMessage": msg,
            ])
            return [
                "ok": true,
                "action": "skipped",
                "reason": "busy",
                "message": msg,
            ]
        }
        defer { lock.release() }

        guard FileManager.default.fileExists(atPath: Constants.appPath.path) else {
            let msg = "未找到 Grok Bot.app，无法保活"
            UpdaterLog.warning(msg)
            try StatusStore.writeStatus(stateDir, patch: [
                "lastKeepaliveAt": nowISO(),
                "lastKeepaliveResult": "missing_app",
                "lastKeepaliveMessage": msg,
                "grokBotRunning": false,
            ])
            return [
                "ok": false,
                "action": "none",
                "reason": "missing_app",
                "message": msg,
            ]
        }

        let running = try AppOps.appRunning()
        let stale = isDesktopStatusStale(olderThan: unresponsiveSec)
        let pidMismatch = hasPidMismatch()

        switch decideAction(running: running, stale: stale, pidMismatch: pidMismatch) {
        case .healthy:
            UpdaterLog.debug("Keepalive: Grok Bot is running and responsive")
            try StatusStore.writeStatus(stateDir, patch: [
                "lastKeepaliveAt": nowISO(),
                "lastKeepaliveResult": "ok",
                "lastKeepaliveMessage": "Grok Bot 在线",
                "grokBotRunning": true,
            ])
            return [
                "ok": true,
                "action": "none",
                "reason": "healthy",
                "running": true,
            ]
        case .relaunch(let reason):
            if !canRelaunch(lastRelaunchAt: lastRelaunchDate(stateDir: stateDir)) {
                let msg = "保活冷却中，稍后重试"
                UpdaterLog.info(msg)
                try StatusStore.writeStatus(stateDir, patch: [
                    "lastKeepaliveAt": nowISO(),
                    "lastKeepaliveResult": "cooldown",
                    "lastKeepaliveMessage": msg,
                    "grokBotRunning": running,
                ])
                return [
                    "ok": true,
                    "action": "skipped",
                    "reason": "cooldown",
                    "message": msg,
                ]
            }
            switch reason {
            case "not_running":
                UpdaterLog.warning("Keepalive: Grok Bot is not running; launching")
            case "pid_mismatch":
                UpdaterLog.warning("Keepalive: desktop-status pid mismatch; restarting")
            default:
                UpdaterLog.warning(
                    "Keepalive: desktop-status stale (>\(Int(unresponsiveSec))s); restarting"
                )
            }
            return try performRelaunch(reason: reason, running: running, stateDir: stateDir)
        }
    }

    private static func performRelaunch(reason: String, running: Bool, stateDir: URL) throws -> [String: Any] {

        if running {
            try AppOps.forceQuitApp()
        }
        try AppOps.launchApp()

        // Brief wait so status can refresh.
        Thread.sleep(forTimeInterval: 3)
        let nowRunning = (try? AppOps.appRunning()) ?? false
        let msg = nowRunning
            ? "已重新拉起 Grok Bot（\(reason)）"
            : "已尝试拉起 Grok Bot（\(reason)），进程尚未确认"

        try StatusStore.writeStatus(stateDir, patch: [
            "lastKeepaliveAt": nowISO(),
            "lastKeepaliveResult": nowRunning ? "relaunched" : "relaunch_pending",
            "lastKeepaliveMessage": msg,
            "lastRelaunchAt": nowISO(),
            "lastRelaunchReason": reason,
            "grokBotRunning": nowRunning,
        ])
        UpdaterLog.info(msg)
        return [
            "ok": true,
            "action": "relaunched",
            "reason": reason,
            "running": nowRunning,
            "message": msg,
        ]
    }

    private static func isDesktopStatusStale(olderThan sec: TimeInterval) -> Bool {
        let path = Constants.desktopStatusPath
        guard FileManager.default.fileExists(atPath: path.path),
              let attrs = try? FileManager.default.attributesOfItem(atPath: path.path),
              let mtime = attrs[.modificationDate] as? Date else {
            return false
        }
        return isModificationStale(mtime: mtime, olderThan: sec)
    }

    private static func hasPidMismatch() -> Bool {
        let desk = AppOps.readDesktopStatus()
        guard let pid = parsePid(desk["pid"]) else { return false }
        return !pidExists(pid)
    }

    static func parsePid(_ value: Any?) -> Int32? {
        guard let value else { return nil }
        if let n = value as? Int { return Int32(n) }
        if let n = value as? NSNumber { return n.int32Value }
        if let s = value as? String, let n = Int32(s) { return n }
        return nil
    }

    private static func lastRelaunchDate(stateDir: URL) -> Date? {
        let st = StatusStore.loadStatus(stateDir)
        guard let last = st["lastRelaunchAt"] as? String else { return nil }
        return parseISO(last)
    }

    static func parseISO(_ s: String) -> Date? {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        df.timeZone = TimeZone.current
        if let d = df.date(from: s) { return d }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate, .withColonSeparatorInTime]
        return iso.date(from: s)
    }
}
