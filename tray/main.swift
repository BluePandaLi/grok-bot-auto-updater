import AppKit
import Foundation

// Grok Bot Updater — menu bar companion for the unofficial auto updater.
// MIT License. Copyright (c) 2026 Xin Li.

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var refreshTimer: Timer?
    private var checkTask: Process?
    private var rootDir: URL!
    private var stateDir: URL!
    private var logPath: URL!
    private var pythonPath = "/usr/bin/python3"
    private var updaterScript: URL!

    func applicationDidFinishLaunching(_ notification: Notification) {
        resolvePaths()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let img = menuBarImage()
            button.image = img
            button.image?.isTemplate = true
            // Text makes the item obvious next to other extras (and in screenshots).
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
        // Refresh status file once at launch (no network).
        runUpdater(arguments: ["--status"], wait: false)
        refreshButton()
    }

    private func resolvePaths() {
        let appUrl = Bundle.main.bundleURL
        // Prefer sibling of the .app (repo layout): ~/grok-bot-auto-updater/Grok Bot Updater.app
        let siblingRoot = appUrl.deletingLastPathComponent()
        let candidate = siblingRoot.appendingPathComponent("grok_bot_updater.py")
        if FileManager.default.fileExists(atPath: candidate.path) {
            rootDir = siblingRoot
        } else if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let cfg = support.appendingPathComponent("grok-bot-auto-updater/tray-config.json")
            if let data = try? Data(contentsOf: cfg),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let root = obj["root"] as? String {
                rootDir = URL(fileURLWithPath: root)
            } else {
                rootDir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("grok-bot-auto-updater")
            }
        } else {
            rootDir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("grok-bot-auto-updater")
        }
        updaterScript = rootDir.appendingPathComponent("grok_bot_updater.py")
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
        // Fallback: draw a simple up-arrow template.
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
        let paused = (st["paused"] as? Bool) ?? FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("paused").path)
        let running = (st["running"] as? Bool) ?? false
        var tip = "Grok Bot Updater"
        if let ver = st["installedVersion"] as? String { tip += " · \(ver)" }
        if paused { tip += " · 已暂停" }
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
        let paused = (st["paused"] as? Bool) ?? FileManager.default.fileExists(atPath: stateDir.appendingPathComponent("paused").path)
        let running = (st["running"] as? Bool) ?? false
        let result = (st["lastResult"] as? String) ?? ""
        let message = (st["lastMessage"] as? String) ?? ""
        let lastCheck = (st["lastCheckAt"] as? String) ?? "尚未检查"
        let busy = running || result == "checking" || result == "installing" || checkTask?.isRunning == true

        let title = menu.addItem(withTitle: "Grok Bot \(ver)", action: nil, keyEquivalent: "")
        title.isEnabled = false

        var statusLine = "上次检查：\(shortTime(lastCheck))"
        if !message.isEmpty { statusLine += " · \(message)" }
        let statusItem = menu.addItem(withTitle: statusLine, action: nil, keyEquivalent: "")
        statusItem.isEnabled = false

        if busy {
            let busyItem = menu.addItem(withTitle: result == "installing" ? "状态：正在安装…" : "状态：正在检查…", action: nil, keyEquivalent: "")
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

        let log = menu.addItem(withTitle: "打开日志", action: #selector(openLog), keyEquivalent: "")
        log.target = self

        let folder = menu.addItem(withTitle: "打开安装目录", action: #selector(openRoot), keyEquivalent: "")
        folder.target = self

        menu.addItem(NSMenuItem.separator())

        let quit = menu.addItem(withTitle: "退出菜单栏", action: #selector(quitTray), keyEquivalent: "q")
        quit.target = self
    }

    private func shortTime(_ iso: String) -> String {
        // Show local-looking substring; full ISO already local from Python.
        if iso.count >= 19 {
            let idx = iso.index(iso.startIndex, offsetBy: 11)
            let end = iso.index(iso.startIndex, offsetBy: 16)
            let dayEnd = iso.index(iso.startIndex, offsetBy: 10)
            return "\(iso[iso.startIndex..<dayEnd]) \(iso[idx..<end])"
        }
        return iso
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

    @objc private func openLog() {
        NSWorkspace.shared.open(logPath)
    }

    @objc private func openRoot() {
        NSWorkspace.shared.open(rootDir)
    }

    @objc private func quitTray() {
        // Stop KeepAlive relaunch for this session by bootout, then quit.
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
        guard FileManager.default.fileExists(atPath: updaterScript.path) else {
            writeLocalStatusError("找不到 grok_bot_updater.py：\(updaterScript.path)")
            return
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: pythonPath)
        task.arguments = [updaterScript.path] + arguments
        task.currentDirectoryURL = rootDir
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
                        if let menu = self?.statusItem.menu, menu.supermenu != nil || true {
                            // Menu may be closed; next open rebuilds.
                        }
                    }
                }
            }
        } catch {
            writeLocalStatusError("无法启动更新脚本: \(error.localizedDescription)")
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
        if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: path)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
