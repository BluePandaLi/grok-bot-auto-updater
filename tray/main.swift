import AppKit
import Foundation

// Grok Bot Updater — menu bar companion for the unofficial auto updater.
// MIT License. Copyright (c) 2026 Xin Li.

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var refreshTimer: Timer?
    private var checkTask: Process?
    private var stateDir: URL!
    private var logPath: URL!
    private var updaterBinary: URL!

    func applicationDidFinishLaunching(_ notification: Notification) {
        resolvePaths()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let img = menuBarImage()
            button.image = img
            button.image?.isTemplate = true
            button.title = "GB↑"
            button.toolTip = "Grok Bot Updater"
            button.appearsDisabled = false
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuildMenu(menu)
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            self?.refreshButton()
        }
        RunLoop.main.add(refreshTimer!, forMode: .common)
        runUpdater(arguments: ["--status"], wait: false)
        refreshButton()
    }

    private func resolvePaths() {
        // Prefer the CLI embedded next to the tray executable inside the .app bundle.
        let bundle = Bundle.main.bundleURL
        let embedded = bundle
            .appendingPathComponent("Contents/MacOS/grok-bot-updater")
        let sibling = bundle
            .deletingLastPathComponent()
            .appendingPathComponent("grok-bot-updater")
        if FileManager.default.fileExists(atPath: embedded.path) {
            updaterBinary = embedded
        } else if FileManager.default.fileExists(atPath: sibling.path) {
            // Dev layout: repo-root CLI beside a staged .app
            updaterBinary = sibling
        } else {
            updaterBinary = embedded
        }
        stateDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("grok-bot-auto-updater")
        logPath = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Logs/grok-bot-auto-updater/updater.log")
    }

    private func menuBarImage() -> NSImage {
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            img.isTemplate = true
            img.size = NSSize(width: 18, height: 18)
            return img
        }
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size)
        img.lockFocus()
        NSColor.black.setStroke()
        NSColor.black.setFill()
        let circle = NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 16, height: 16))
        circle.lineWidth = 1.4
        circle.stroke()
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 9, y: 13))
        arrow.line(to: NSPoint(x: 5, y: 8))
        arrow.line(to: NSPoint(x: 7.5, y: 8))
        arrow.line(to: NSPoint(x: 7.5, y: 5))
        arrow.line(to: NSPoint(x: 10.5, y: 5))
        arrow.line(to: NSPoint(x: 10.5, y: 8))
        arrow.line(to: NSPoint(x: 13, y: 8))
        arrow.close()
        arrow.fill()
        img.unlockFocus()
        img.isTemplate = true
        return img
    }

    private func loadStatus() -> [String: Any] {
        let path = stateDir.appendingPathComponent("status.json")
        guard let data = try? Data(contentsOf: path),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    private func refreshButton() {
        let st = loadStatus()
        let result = (st["lastResult"] as? String) ?? ""
        let paused = (st["paused"] as? Bool)
            ?? FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("paused").path)
        let keepalivePaused = (st["keepalivePaused"] as? Bool)
            ?? FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("keepalive-paused").path)
        let running = (st["running"] as? Bool) ?? false
        let botRunning = st["grokBotRunning"] as? Bool
        var tip = "Grok Bot Updater"
        if let ver = st["installedVersion"] as? String { tip += " · \(ver)" }
        if let botRunning {
            tip += botRunning ? " · 在线" : " · 离线"
        }
        if keepalivePaused { tip += " · 保活关" }
        if paused { tip += " · 更新暂停" }
        else if running || result == "checking" || result == "installing" { tip += " · 工作中" }
        else if result == "error" { tip += " · 出错" }
        else if result == "update_available" { tip += " · 有更新" }
        else if result == "updated" { tip += " · 已更新" }
        statusItem.button?.toolTip = tip
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu(menu)
    }

    private func rebuildMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let st = loadStatus()
        let ver = (st["installedVersion"] as? String) ?? "?"
        let paused = (st["paused"] as? Bool)
            ?? FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("paused").path)
        let keepalivePaused = (st["keepalivePaused"] as? Bool)
            ?? FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("keepalive-paused").path)
        let running = (st["running"] as? Bool) ?? false
        let botRunning = st["grokBotRunning"] as? Bool
        let result = (st["lastResult"] as? String) ?? ""
        let message = (st["lastMessage"] as? String) ?? ""
        let lastCheck = (st["lastCheckAt"] as? String) ?? "尚未检查"
        let busy = running || result == "checking" || result == "installing" || checkTask?.isRunning == true

        let onlineText: String
        if let botRunning {
            onlineText = botRunning ? "在线" : "未运行"
        } else {
            onlineText = "状态未知"
        }
        let title = menu.addItem(
            withTitle: "Grok Bot \(ver) · \(onlineText)",
            action: nil,
            keyEquivalent: ""
        )
        title.isEnabled = false

        let timeItem = menu.addItem(
            withTitle: "上次检查：\(shortTime(lastCheck))",
            action: nil,
            keyEquivalent: ""
        )
        timeItem.isEnabled = false

        let resultItem = menu.addItem(
            withTitle: checkResultLabel(result: result, message: message),
            action: nil,
            keyEquivalent: ""
        )
        resultItem.isEnabled = false

        if busy {
            let busyItem = menu.addItem(
                withTitle: result == "installing" ? "状态：正在安装…" : "状态：正在检查…",
                action: nil,
                keyEquivalent: ""
            )
            busyItem.isEnabled = false
        }

        menu.addItem(NSMenuItem.separator())

        let autoTitle = paused ? "自动检查：已暂停" : "自动检查：开启（每 30 分钟）"
        let autoItem = menu.addItem(withTitle: autoTitle, action: nil, keyEquivalent: "")
        autoItem.isEnabled = false

        let check = menu.addItem(withTitle: "立即检查更新", action: #selector(checkNow), keyEquivalent: "")
        check.target = self
        check.isEnabled = !busy

        let pauseTitle = paused ? "恢复自动更新" : "暂停自动更新"
        let pause = menu.addItem(withTitle: pauseTitle, action: #selector(togglePause), keyEquivalent: "")
        pause.target = self

        menu.addItem(NSMenuItem.separator())

        let keepTitle = keepalivePaused ? "保活：已暂停" : "保活：开启（每 60 秒）"
        let keepItem = menu.addItem(withTitle: keepTitle, action: nil, keyEquivalent: "")
        keepItem.isEnabled = false

        let keepToggleTitle = keepalivePaused ? "恢复保活" : "暂停保活"
        let keepToggle = menu.addItem(withTitle: keepToggleTitle, action: #selector(toggleKeepalive), keyEquivalent: "")
        keepToggle.target = self

        let ensureNow = menu.addItem(withTitle: "立即检查在线", action: #selector(ensureNow), keyEquivalent: "")
        ensureNow.target = self
        ensureNow.isEnabled = !busy

        menu.addItem(NSMenuItem.separator())

        let log = menu.addItem(withTitle: "打开日志", action: #selector(openLog), keyEquivalent: "")
        log.target = self

        let folder = menu.addItem(withTitle: "在 Finder 中显示", action: #selector(revealApp), keyEquivalent: "")
        folder.target = self

        menu.addItem(NSMenuItem.separator())

        let quit = menu.addItem(withTitle: "退出菜单栏", action: #selector(quitTray), keyEquivalent: "q")
        quit.target = self
    }

    private func shortTime(_ iso: String) -> String {
        if iso.count >= 19 {
            let idx = iso.index(iso.startIndex, offsetBy: 11)
            let end = iso.index(iso.startIndex, offsetBy: 16)
            let dayEnd = iso.index(iso.startIndex, offsetBy: 10)
            return "\(iso[iso.startIndex..<dayEnd]) \(iso[idx..<end])"
        }
        return iso
    }

    private func checkResultLabel(result: String, message: String) -> String {
        let phrase: String
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if msg.contains("Error Domain=") || msg.contains("NSCocoaErrorDomain")
            || msg.contains("File exists") || msg.contains("Code=516")
            || msg.contains("写入冲突") {
            phrase = "写入冲突，稍后再试"
        } else {
            switch result {
            case "up_to_date": phrase = "已是最新"
            case "update_available":
                if msg.contains("发现新版本") {
                    let ver = msg.replacingOccurrences(of: "发现新版本 ", with: "")
                    phrase = ver.isEmpty ? "有更新" : "有更新 \(truncateMenu(ver, 10))"
                } else {
                    phrase = "有更新"
                }
            case "updated":
                phrase = msg.hasPrefix("已更新") ? truncateMenu(msg, 16) : "已更新"
            case "error":
                var t = msg
                for p in ["失败: ", "失败：", "失败:"] where t.hasPrefix(p) {
                    t = String(t.dropFirst(p.count))
                }
                if t.contains("unzip") { phrase = "缺少 unzip" }
                else if t.contains("网络") { phrase = "网络异常" }
                else if t.isEmpty { phrase = "失败" }
                else { phrase = truncateMenu(t, 14) }
            case "paused": phrase = "已暂停"
            case "busy": phrase = "忙碌中"
            case "checking": phrase = "检查中"
            case "installing": phrase = "安装中"
            default:
                phrase = msg.isEmpty ? (result.isEmpty ? "—" : result) : truncateMenu(msg, 14)
            }
        }
        return "检查结果：\(phrase)"
    }

    private func sanitizeMenuMessage(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return s }
        if s.contains("Error Domain=") || s.contains("写入冲突") || s.contains("File exists") {
            return "写入冲突，稍后再试"
        }
        if s.localizedCaseInsensitiveContains("unzip") { return "缺少 unzip" }
        return truncateMenu(s, 24)
    }

    private func truncateMenu(_ s: String, _ maxLen: Int) -> String {
        guard s.count > maxLen else { return s }
        let idx = s.index(s.startIndex, offsetBy: max(0, maxLen - 1))
        return String(s[..<idx]) + "…"
    }

    @objc private func checkNow() {
        runUpdater(arguments: ["--ignore-pause", "--verbose"], wait: false)
        refreshButton()
    }

    @objc private func togglePause() {
        let paused = FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("paused").path)
        let value = paused ? "false" : "true"
        runUpdater(arguments: ["--set-paused", value], wait: true)
        if let menu = statusItem.menu { rebuildMenu(menu) }
        refreshButton()
    }

    @objc private func toggleKeepalive() {
        let paused = FileManager.default.fileExists(
            atPath: stateDir.appendingPathComponent("keepalive-paused").path
        )
        // --set-keepalive true means enabled (not paused)
        let value = paused ? "true" : "false"
        runUpdater(arguments: ["--set-keepalive", value], wait: true)
        if let menu = statusItem.menu { rebuildMenu(menu) }
        refreshButton()
    }

    @objc private func ensureNow() {
        runUpdater(arguments: ["--ensure-running", "--verbose"], wait: false)
        refreshButton()
    }

    @objc private func openLog() {
        NSWorkspace.shared.open(logPath)
    }

    @objc private func revealApp() {
        let appURL = Bundle.main.bundleURL
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    @objc private func quitTray() {
        let label = "com.xinli.grok-bot-auto-updater-tray"
        let uid = getuid()
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        task.arguments = ["bootout", "gui/\(uid)/\(label)"]
        try? task.run()
        task.waitUntilExit()
        NSApp.terminate(nil)
    }

    private func runUpdater(arguments: [String], wait: Bool) {
        if checkTask?.isRunning == true && !wait {
            return
        }
        guard FileManager.default.fileExists(atPath: updaterBinary.path) else {
            writeLocalStatusError("找不到 grok-bot-updater：\(updaterBinary.path)")
            return
        }
        let task = Process()
        task.executableURL = updaterBinary
        task.arguments = arguments
        task.currentDirectoryURL = stateDir
        let out = FileHandle.nullDevice
        task.standardOutput = out
        task.standardError = out
        do {
            try task.run()
            checkTask = task
            if wait {
                task.waitUntilExit()
                checkTask = nil
            } else {
                DispatchQueue.global().async { [weak self] in
                    task.waitUntilExit()
                    DispatchQueue.main.async {
                        self?.checkTask = nil
                        self?.refreshButton()
                    }
                }
            }
        } catch {
            writeLocalStatusError("无法启动更新程序: \(error.localizedDescription)")
        }
    }

    private func writeLocalStatusError(_ message: String) {
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)
        let path = stateDir.appendingPathComponent("status.json")
        var obj = loadStatus()
        obj["lastResult"] = "error"
        obj["lastMessage"] = message
        obj["lastError"] = message
        obj["running"] = false
        if let data = try? JSONSerialization.data(
            withJSONObject: obj,
            options: [.prettyPrinted, .sortedKeys]
        ) {
            try? data.write(to: path)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
