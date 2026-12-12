import Foundation

struct CLIOptions: Equatable {
    var checkOnly = false
    var forceInstall = false
    var status = false
    var ensureRunning = false
    var setPaused: String? = nil
    var setKeepalive: String? = nil
    var ignorePause = false
    var unresponsiveSec = Constants.defaultUnresponsiveSec
    var stateDir = Constants.defaultStateDir
    var logDir = Constants.defaultLogDir
    var verbose = false
}

enum CLIParseResult: Equatable {
    case help
    case options(CLIOptions)
}

enum CLIParseError: Error, Equatable, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self {
        case .message(let s): return s
        }
    }
}

public enum UpdaterCLI {
    public static let helpText = """
        Grok Bot Keeper — keepalive + official update feed

        Options:
          --check-only          Only query the feed; do not install
          --force-install       Install from feed even if version compare is inconclusive
          --status              Print tray status.json and exit
          --ensure-running      Keepalive: relaunch if the process is gone or its pid does not match
          --set-paused true|false
                                Pause or resume automatic updates
          --set-keepalive true|false
                                Enable or pause keepalive (true = enabled)
          --unresponsive-sec N  Accepted for compatibility; no longer restarts a live app
          --ignore-pause        Run even when paused (used by tray 'Check Now')
          --state-dir PATH      Override state directory
          --log-dir PATH        Override log directory
          --verbose             Debug logging
        """

    static func parseArgs(_ argv: [String]) throws -> CLIParseResult { // tested via @testable
        var opts = CLIOptions()
        var i = 0
        while i < argv.count {
            let arg = argv[i]
            switch arg {
            case "--check-only":
                opts.checkOnly = true
            case "--force-install":
                opts.forceInstall = true
            case "--status":
                opts.status = true
            case "--ensure-running":
                opts.ensureRunning = true
            case "--set-paused":
                i += 1
                guard i < argv.count, argv[i] == "true" || argv[i] == "false" else {
                    throw CLIParseError.message("--set-paused requires true|false")
                }
                opts.setPaused = argv[i]
            case "--set-keepalive":
                i += 1
                guard i < argv.count, argv[i] == "true" || argv[i] == "false" else {
                    throw CLIParseError.message("--set-keepalive requires true|false")
                }
                opts.setKeepalive = argv[i]
            case "--ignore-pause":
                opts.ignorePause = true
            case "--unresponsive-sec":
                i += 1
                guard i < argv.count, let sec = TimeInterval(argv[i]), sec > 0 else {
                    throw CLIParseError.message("--unresponsive-sec requires a positive number")
                }
                opts.unresponsiveSec = sec
            case "--state-dir":
                i += 1
                guard i < argv.count else {
                    throw CLIParseError.message("--state-dir requires a path")
                }
                opts.stateDir = URL(fileURLWithPath: argv[i])
            case "--log-dir":
                i += 1
                guard i < argv.count else {
                    throw CLIParseError.message("--log-dir requires a path")
                }
                opts.logDir = URL(fileURLWithPath: argv[i])
            case "--verbose", "-v":
                opts.verbose = true
            case "--help", "-h":
                return .help
            default:
                throw CLIParseError.message("unknown argument \(arg)")
            }
            i += 1
        }
        return .options(opts)
    }

    public static func run(_ argv: [String] = Array(CommandLine.arguments.dropFirst())) -> Int32 {
        let opts: CLIOptions
        do {
            switch try parseArgs(argv) {
            case .help:
                print(helpText)
                return 0
            case .options(let o):
                opts = o
            }
        } catch {
            fputs("error: \(error)\n", stderr)
            return 2
        }

        let stateDir = opts.stateDir

        do {
            try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)

            if let paused = opts.setPaused {
                try UpdaterLog.setup(logDir: opts.logDir, verbose: opts.verbose)
                try StatusStore.setPaused(stateDir, paused: paused == "true")
                StatusStore.printJSON(StatusStore.loadStatus(stateDir))
                return 0
            }

            if let keepalive = opts.setKeepalive {
                try UpdaterLog.setup(logDir: opts.logDir, verbose: opts.verbose)
                try StatusStore.setKeepalivePaused(stateDir, paused: keepalive != "true")
                StatusStore.printJSON(StatusStore.loadStatus(stateDir))
                return 0
            }

            if opts.status {
                let data = try Installer.refreshInstalledStatus(stateDir: stateDir)
                let running = (try? AppOps.appRunning()) ?? false
                var merged = data
                merged["grokBotRunning"] = running
                merged["keepalivePaused"] = StatusStore.isKeepalivePaused(stateDir)
                StatusStore.printJSON(merged)
                return 0
            }

            try UpdaterLog.setup(logDir: opts.logDir, verbose: opts.verbose)

            if opts.ensureRunning {
                UpdaterLog.info("keepalive ensure-running")
                let result = try Watchdog.ensureRunning(
                    stateDir: stateDir,
                    unresponsiveSec: opts.unresponsiveSec
                )
                StatusStore.printJSONLine(result)
                return (result["ok"] as? Bool) == false ? 1 : 0
            }

            UpdaterLog.info("grok-bot-keeper starting")

            let lock = UpdateLock(stateDir: stateDir)
            guard try lock.acquire(blocking: false) else {
                let msg = "另一个更新进程正在运行"
                UpdaterLog.info(msg)
                try StatusStore.writeStatus(stateDir, patch: [
                    "lastResult": "busy",
                    "lastMessage": msg,
                    "lastCheckAt": nowISO(),
                    "lastCheckOk": true,
                    "running": true,
                ])
                StatusStore.printJSONLine([
                    "ok": true,
                    "busy": true,
                    "message": msg,
                ])
                return 0
            }
            defer {
                do {
                    let st = StatusStore.loadStatus(stateDir)
                    if (st["running"] as? Bool) == true, (st["lastResult"] as? String) == "checking" {
                        try StatusStore.writeStatus(stateDir, patch: ["running": false])
                    } else if (st["lastResult"] as? String) != "installing" {
                        try StatusStore.writeStatus(stateDir, patch: ["running": false])
                    }
                } catch {}
                lock.release()
            }

            if StatusStore.isPaused(stateDir), !opts.ignorePause, !opts.checkOnly {
                let msg = "自动更新已暂停，跳过"
                UpdaterLog.info(msg)
                try StatusStore.writeStatus(stateDir, patch: [
                    "lastResult": "paused",
                    "lastMessage": msg,
                    "lastCheckAt": nowISO(),
                    "lastCheckOk": true,
                    "running": false,
                    "paused": true,
                ])
                StatusStore.printJSONLine([
                    "ok": true,
                    "paused": true,
                    "message": msg,
                ])
                return 0
            }

            try StatusStore.writeStatus(stateDir, patch: [
                "running": true,
                "lastResult": "checking",
                "lastMessage": "正在检查更新…",
                "lastCheckAt": nowISO(),
            ])

            let current = try readAppVersion()

            if opts.checkOnly {
                let info = try FeedClient.fetchUpdateInfo(currentVersion: current)
                var result: [String: Any] = ["installed": current]
                if let info {
                    result["update"] = info.asDictionary
                } else {
                    result["update"] = NSNull()
                }
                let newer = info.map { versionNewer($0.name, current) } ?? false
                let message: String
                if let info, newer {
                    message = "发现新版本 \(info.name)"
                } else {
                    message = "已是最新"
                }
                try StatusStore.writeStatus(stateDir, patch: [
                    "installedVersion": current,
                    "feedVersion": info.map { $0.name } ?? NSNull(),
                    "lastResult": newer ? "update_available" : "up_to_date",
                    "lastMessage": message,
                    "lastCheckAt": nowISO(),
                    "lastCheckOk": true,
                    "running": false,
                    "lastError": NSNull(),
                ])
                StatusStore.printJSON(result)
                return 0
            }

            guard let info = try FeedClient.fetchUpdateInfo(currentVersion: current) else {
                try StatusStore.writeStatus(stateDir, patch: [
                    "installedVersion": current,
                    "feedVersion": NSNull(),
                    "lastResult": "up_to_date",
                    "lastMessage": "已是最新",
                    "lastCheckAt": nowISO(),
                    "lastCheckOk": true,
                    "running": false,
                    "lastError": NSNull(),
                ])
                UpdaterLog.info("Nothing to do")
                StatusStore.printJSONLine([
                    "ok": true,
                    "updated": false,
                    "version": current,
                ])
                return 0
            }

            if !opts.forceInstall, !versionNewer(info.name, current) {
                try StatusStore.writeStatus(stateDir, patch: [
                    "installedVersion": current,
                    "feedVersion": info.name,
                    "lastResult": "up_to_date",
                    "lastMessage": "已是最新",
                    "lastCheckAt": nowISO(),
                    "lastCheckOk": true,
                    "running": false,
                    "lastError": NSNull(),
                ])
                UpdaterLog.info("Already up to date (\(current))")
                StatusStore.printJSONLine([
                    "ok": true,
                    "updated": false,
                    "version": current,
                    "feed": info.name,
                ])
                return 0
            }

            var result = try Installer.installUpdate(
                downloadURL: info.url,
                newVersion: info.name,
                stateDir: stateDir
            )
            result["updated"] = true
            let toVersion = result["to"] as? String ?? current
            try StatusStore.writeStatus(stateDir, patch: [
                "installedVersion": toVersion,
                "feedVersion": toVersion,
                "lastResult": "updated",
                "lastMessage": "已更新到 \(toVersion)",
                "lastCheckAt": nowISO(),
                "lastCheckOk": true,
                "running": false,
                "lastError": NSNull(),
                "lastSuccessAt": nowISO(),
            ])
            StatusStore.printJSON(result)
            return 0
        } catch {
            UpdaterLog.error("Updater failed: \(error)")
            var ver: Any = NSNull()
            if FileManager.default.fileExists(atPath: Constants.appPath.path),
               let v = try? readAppVersion() {
                ver = v
            }
            let short = Messages.friendlyError(error)
            _ = try? StatusStore.writeStatus(stateDir, patch: [
                "installedVersion": ver,
                "lastResult": "error",
                "lastMessage": short,
                "lastCheckAt": nowISO(),
                "lastCheckOk": false,
                "running": false,
                "lastError": short,
            ])
            StatusStore.printJSONLine([
                "ok": false,
                "error": short,
            ])
            return 1
        }
    }
}
