import AppKit
import Foundation

// Grok Bot Keeper — menu bar companion (keepalive + auto update).
// MIT License. Copyright (c) 2026 Xin Li.
//
// Menu copy is in tray/l10n/<lang>.lproj/Localizable.strings and follows the
// macOS language list. English is the fallback.

private enum MenuL10n {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: text(key), locale: Locale.current, arguments: args)
    }
}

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
            button.title = "GK↑"
            button.toolTip = "Grok Bot Keeper"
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
            .appendingPathComponent("Contents/MacOS/grok-bot-keeper")
        let sibling = bundle
            .deletingLastPathComponent()
            .appendingPathComponent("grok-bot-keeper")
        if FileManager.default.fileExists(atPath: embedded.path) {
            updaterBinary = embedded
        } else if FileManager.default.fileExists(atPath: sibling.path) {
            // Dev layout: repo-root CLI beside a staged .app
            updaterBinary = sibling
        } else {
            updaterBinary = embedded
        }
        stateDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("grok-bot-keeper")
        logPath = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Logs/grok-bot-keeper/keeper.log")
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
        var parts = ["Grok Bot Keeper"]
        if let ver = st["installedVersion"] as? String, !ver.isEmpty { parts.append(ver) }
        if let botRunning {
            parts.append(botRunning ? MenuL10n.text("Online") : MenuL10n.text("Offline"))
        }
        if keepalivePaused { parts.append(MenuL10n.text("Keepalive off")) }
        if paused { parts.append(MenuL10n.text("Updates paused")) }
        else if running || result == "checking" || result == "installing" {
            parts.append(MenuL10n.text("Working"))
        } else if result == "error" { parts.append(MenuL10n.text("Error")) }
        else if result == "update_available" { parts.append(MenuL10n.text("Update available")) }
        else if result == "updated" { parts.append(MenuL10n.text("Updated")) }
        statusItem.button?.toolTip = parts.joined(separator: " · ")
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
        let lastCheck = (st["lastCheckAt"] as? String) ?? MenuL10n.text("Not checked yet")
        let busy = running || result == "checking" || result == "installing" || checkTask?.isRunning == true

        let onlineText: String
        if let botRunning {
            onlineText = botRunning ? MenuL10n.text("Online") : MenuL10n.text("Not running")
        } else {
            onlineText = MenuL10n.text("Unknown")
        }
        let title = menu.addItem(
            withTitle: MenuL10n.format("Grok Bot %1$@ · %2$@", ver, onlineText),
            action: nil,
            keyEquivalent: ""
        )
        title.isEnabled = false

        let timeItem = menu.addItem(
            withTitle: MenuL10n.format("Last check: %@", shortTime(lastCheck)),
            action: nil,
            keyEquivalent: ""
        )
        timeItem.isEnabled = false

        let resultItem = menu.addItem(
            withTitle: checkResultLabel(
                result: result,
                message: message,
                feedVersion: st["feedVersion"] as? String,
                installedVersion: st["installedVersion"] as? String
            ),
            action: nil,
            keyEquivalent: ""
        )
        resultItem.isEnabled = false

        if busy {
            let busyItem = menu.addItem(
                withTitle: result == "installing"
                    ? MenuL10n.text("Status: Installing…")
                    : MenuL10n.text("Status: Checking…"),
                action: nil,
                keyEquivalent: ""
            )
            busyItem.isEnabled = false
        }

        menu.addItem(NSMenuItem.separator())

        let autoTitle = paused
            ? MenuL10n.text("Auto-check: Paused")
            : MenuL10n.text("Auto-check: On (every 30 min)")
        let autoItem = menu.addItem(withTitle: autoTitle, action: nil, keyEquivalent: "")
        autoItem.isEnabled = false

        let check = menu.addItem(
            withTitle: MenuL10n.text("Check for Updates Now"),
            action: #selector(checkNow),
            keyEquivalent: ""
        )
        check.target = self
        check.isEnabled = !busy

        let pauseTitle = paused
            ? MenuL10n.text("Resume Auto-Update")
            : MenuL10n.text("Pause Auto-Update")
        let pause = menu.addItem(withTitle: pauseTitle, action: #selector(togglePause), keyEquivalent: "")
        pause.target = self

        menu.addItem(NSMenuItem.separator())

        let keepTitle = keepalivePaused
            ? MenuL10n.text("Keepalive: Paused")
            : MenuL10n.text("Keepalive: On (every 60 sec)")
        let keepItem = menu.addItem(withTitle: keepTitle, action: nil, keyEquivalent: "")
        keepItem.isEnabled = false

        let keepToggleTitle = keepalivePaused
            ? MenuL10n.text("Resume Keepalive")
            : MenuL10n.text("Pause Keepalive")
        let keepToggle = menu.addItem(
            withTitle: keepToggleTitle,
            action: #selector(toggleKeepalive),
            keyEquivalent: ""
        )
        keepToggle.target = self

        let ensureNow = menu.addItem(
            withTitle: MenuL10n.text("Check Online Now"),
            action: #selector(ensureNow),
            keyEquivalent: ""
        )
        ensureNow.target = self
        ensureNow.isEnabled = !busy

        menu.addItem(NSMenuItem.separator())

        let log = menu.addItem(
            withTitle: MenuL10n.text("Open Log"),
            action: #selector(openLog),
            keyEquivalent: ""
        )
        log.target = self

        let folder = menu.addItem(
            withTitle: MenuL10n.text("Reveal in Finder"),
            action: #selector(revealApp),
            keyEquivalent: ""
        )
        folder.target = self

        menu.addItem(NSMenuItem.separator())

        let quit = menu.addItem(
            withTitle: MenuL10n.text("Quit Menu Bar"),
            action: #selector(quitTray),
            keyEquivalent: "q"
        )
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

    private func checkResultLabel(
        result: String,
        message: String,
        feedVersion: String?,
        installedVersion: String?
    ) -> String {
        let phrase = resultPhrase(
            result: result,
            message: message,
            feedVersion: feedVersion,
            installedVersion: installedVersion
        )
        return MenuL10n.format("Check result: %@", phrase)
    }

    /// Status codes stay stable in status.json. The menu translates them, and still
    /// recognizes the Chinese phrases older CLI builds wrote into lastMessage.
    private func resultPhrase(
        result: String,
        message: String,
        feedVersion: String?,
        installedVersion: String?
    ) -> String {
        let msg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if isWriteConflict(msg) {
            return MenuL10n.text("Write conflict. Try again shortly.")
        }
        switch result {
        case "up_to_date":
            return MenuL10n.text("Up to date")
        case "update_available":
            if let ver = cleanVersion(feedVersion) ?? versionToken(in: msg) {
                return MenuL10n.format("Update %@", truncateMenu(ver, 10))
            }
            return MenuL10n.text("Update available")
        case "updated":
            if let ver = versionToken(in: msg) ?? cleanVersion(installedVersion) {
                return MenuL10n.format("Updated to %@", truncateMenu(ver, 10))
            }
            return MenuL10n.text("Updated")
        case "error":
            return errorPhrase(msg)
        case "paused":
            return MenuL10n.text("Paused")
        case "busy":
            return MenuL10n.text("Busy")
        case "checking":
            return MenuL10n.text("Checking")
        case "installing":
            return MenuL10n.text("Installing")
        default:
            let stripped = stripResultPrefix(msg)
            if let known = knownStoredPhrase(stripped) { return known }
            if msg.isEmpty { return result.isEmpty ? "—" : result }
            return truncateMenu(msg, 14)
        }
    }

    private func errorPhrase(_ msg: String) -> String {
        let t = stripResultPrefix(msg)
        if isWriteConflict(t) { return MenuL10n.text("Write conflict. Try again shortly.") }
        if t.localizedCaseInsensitiveContains("unzip") { return MenuL10n.text("unzip is missing") }
        if isNetwork(t) { return MenuL10n.text("Network error") }
        if let known = knownStoredPhrase(t) { return known }
        if t.isEmpty { return MenuL10n.text("Failed") }
        return truncateMenu(t, 14)
    }

    private func stripResultPrefix(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "失败: ", "失败：", "失败:",
            "檢查結果：", "检查结果：", "检查结果:",
            "結果：", "结果：", "结果:",
            "Failed: ", "Error: ",
        ]
        var changed = true
        while changed {
            changed = false
            for prefix in prefixes where t.hasPrefix(prefix) {
                t = String(t.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
        }
        return t
    }

    private func isWriteConflict(_ text: String) -> Bool {
        text.contains("Error Domain=")
            || text.contains("NSCocoaErrorDomain")
            || text.contains("File exists")
            || text.contains("Code=516")
            || text.contains("写入冲突")
            || text.contains("寫入衝突")
            || text.contains("状态写入")
            || text.contains("狀態寫入")
            || text.localizedCaseInsensitiveContains("write conflict")
    }

    private func isNetwork(_ text: String) -> Bool {
        text.contains("网络")
            || text.contains("網路")
            || text.contains("網絡")
            || text.localizedCaseInsensitiveContains("network")
    }

    private func knownStoredPhrase(_ text: String) -> String? {
        let exact: [String: String] = [
            "已是最新": "Up to date",
            "有更新": "Update available",
            "已更新": "Updated",
            "已暂停": "Paused",
            "已暫停": "Paused",
            "自动更新已暂停": "Paused",
            "自动更新已暂停，跳过": "Paused",
            "自動更新已暫停": "Paused",
            "自動更新已暫停，跳過": "Paused",
            "忙碌中": "Busy",
            "检查中": "Checking",
            "檢查中": "Checking",
            "安装中": "Installing",
            "安裝中": "Installing",
            "正在检查更新…": "Checking",
            "正在檢查更新…": "Checking",
            "失败": "Failed",
            "失敗": "Failed",
            "写入冲突，稍后再试": "Write conflict. Try again shortly.",
            "寫入衝突，稍後再試": "Write conflict. Try again shortly.",
            "缺少 unzip": "unzip is missing",
            "网络异常": "Network error",
            "網路異常": "Network error",
            "網絡異常": "Network error",
            "无法读版本": "Couldn't read the version",
            "無法讀版本": "Couldn't read the version",
            "另一个更新进程正在运行": "Busy",
            "另一個更新進程正在運行": "Busy",
            "Up to date": "Up to date",
            "Update available": "Update available",
            "Updated": "Updated",
            "Paused": "Paused",
            "Busy": "Busy",
            "Checking": "Checking",
            "Installing": "Installing",
            "Failed": "Failed",
            "Write conflict. Try again shortly.": "Write conflict. Try again shortly.",
            "unzip is missing": "unzip is missing",
            "Network error": "Network error",
            "Couldn't read the version": "Couldn't read the version",
        ]
        if let key = exact[text] { return MenuL10n.text(key) }
        if text.hasPrefix("发现新版本") || text.hasPrefix("發現新版本") {
            if let ver = versionToken(in: text) {
                return MenuL10n.format("Update %@", truncateMenu(ver, 10))
            }
            return MenuL10n.text("Update available")
        }
        if text.hasPrefix("已更新到") || text.hasPrefix("Updated to ") {
            if let ver = versionToken(in: text) {
                return MenuL10n.format("Updated to %@", truncateMenu(ver, 10))
            }
            return MenuL10n.text("Updated")
        }
        if text.hasPrefix("正在安装") || text.hasPrefix("正在安裝") {
            return MenuL10n.text("Installing")
        }
        return nil
    }

    private func cleanVersion(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let version = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !version.isEmpty, version != "?" else { return nil }
        return version
    }

    private func versionToken(in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)+"#) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let swiftRange = Range(match.range, in: text) else { return nil }
        return String(text[swiftRange])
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
        let label = "com.xinli.grok-bot-keeper-tray"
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
            writeLocalStatusError(
                MenuL10n.format("Couldn't find grok-bot-keeper: %@", updaterBinary.path)
            )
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
            writeLocalStatusError(
                MenuL10n.format("Couldn't start the updater: %@", error.localizedDescription)
            )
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
