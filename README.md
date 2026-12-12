# Grok Bot Auto Updater

Unofficial background updater for the **Grok Bot** macOS desktop app, with a **menu bar tray** ordinary people can use.

It watches the official Cursor/Grok Bot update feed, downloads the zip when a newer version is published, verifies the Developer ID signature (Team ID `DCNK4UB866`, bundle id `com.anysphere.sand`), backs up the current app, replaces `/Applications/Grok Bot.app`, and relaunches it.

> Not affiliated with Anysphere / Cursor / xAI. Use at your own risk.

## Features

- Installs like a normal Mac app to **`/Applications/Grok Bot Updater.app`**
- **Menu bar icon** titled **GB↑** (teal circle + up arrow) — see version, last check, pause/resume, check now, open logs. If the menu bar is crowded, macOS may tuck it under the overflow chevron (`«`); hold ⌘ and drag icons to reorder.
- **LaunchAgent** every **30 minutes** (+ at login) runs the Swift updater CLI embedded in the app
- Shared **file lock** so tray and LaunchAgent never install at the same time
- **Pause flag** honored by both the tray and the scheduled job
- Signature + Gatekeeper checks before replace; rollback on failure

## Requirements

- macOS Apple Silicon (`darwin-arm64`)
- Command Line Tools (`swiftc`, `iconutil`)
- User logged in (FileVault unlock completed)
- Write access to `/Applications`

## Install

```bash
cd ~/grok-bot-auto-updater   # or wherever you cloned the repo
./install.sh
```

This will:

1. Build `Grok Bot Updater.app` (menu bar + embedded `grok-bot-updater` CLI)
2. Install it to **`/Applications/Grok Bot Updater.app`**
3. Install LaunchAgent `com.xinli.grok-bot-auto-updater` (every 30 minutes)
4. Install LaunchAgent `com.xinli.grok-bot-auto-updater-tray` (open the menu bar app at login)
5. Open the app now

After install you can open it from Launchpad / Applications like any other app.

### Menu bar controls

| Item | What it does |
|------|----------------|
| Grok Bot *version* | Current installed version |
| 上次检查 / last check | Time + result (最新 / 有更新 / 失败 / 安装中) |
| 自动检查 | Shows whether the 30‑minute job is active or paused |
| 立即检查更新 | Runs the updater now (ignores pause for this one run) |
| 暂停/恢复自动更新 | Writes a pause flag; LaunchAgent will skip installs |
| 打开日志 | Opens `updater.log` |
| 在 Finder 中显示 | Reveals `/Applications/Grok Bot Updater.app` |
| 退出菜单栏 | Quits the tray icon until next login (scheduled updates keep running) |

### Manual CLI

The updater binary lives inside the app bundle:

```bash
"/Applications/Grok Bot Updater.app/Contents/MacOS/grok-bot-updater" --check-only
"/Applications/Grok Bot Updater.app/Contents/MacOS/grok-bot-updater" --verbose
"/Applications/Grok Bot Updater.app/Contents/MacOS/grok-bot-updater" --status
"/Applications/Grok Bot Updater.app/Contents/MacOS/grok-bot-updater" --set-paused true
"/Applications/Grok Bot Updater.app/Contents/MacOS/grok-bot-updater" --set-paused false
```

Rebuild + reinstall:

```bash
./install.sh
```

Dev-only build (staging app in the repo, not copied to `/Applications`):

```bash
./tray/build_app.sh
```

Logs: `~/Library/Logs/grok-bot-auto-updater/updater.log`  
State / backups / `status.json`: `~/Library/Application Support/grok-bot-auto-updater/`

## Uninstall

```bash
./uninstall.sh
```

Removes LaunchAgents and deletes `/Applications/Grok Bot Updater.app`.

## How it works

1. Read `CFBundleShortVersionString` from `/Applications/Grok Bot.app`.
2. `GET https://api2.cursor.sh/updates/api/update/darwin-arm64/sand/{version}/stable`
3. If `name` is newer, download `url` (official zip).
4. Unzip, `codesign --verify --deep --strict`, check Team ID + bundle id, `spctl --assess`.
5. Copy current app to a backup folder (keeps last 3).
6. Quit Grok Bot (AppleScript quit, then SIGTERM if needed).
7. Replace the app, clear quarantine xattr, launch with `open -a`.
8. Confirm `desktop-status.json` `appVersion` (and prefer `signedIn: true`). On failure, restore backup and relaunch.

The tray only **orchestrates** the embedded Swift CLI; it does not download or replace Grok Bot itself.

## Risks / limits

- **Brief disconnect**: while Grok Bot restarts, connected computers / bots drop for a short time.
- **FileVault**: after a full reboot, agents cannot run until you unlock the user session.
- **Unofficial**: if Anysphere changes the feed URL, zip layout, or signing, the updater will abort (and keep / restore the old app).
- **Only arm64** stable feed is wired in this version.
- The updater app is **ad-hoc signed** (local). Gatekeeper may ask you to allow it the first time.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Xin Li.

## 中文说明

这是给 Mac 上 **Grok Bot** 桌面客户端用的非官方自动更新工具，并带有**菜单栏托盘**：

- 安装后会出现在 **`/Applications/Grok Bot Updater.app`**，可从启动台打开
- 菜单栏图标（标题 **GB↑**）：看当前版本、上次检查结果、暂停/恢复、立即检查、打开日志
- 后台 LaunchAgent **每 30 分钟**跑 app 内嵌的 Swift 更新程序
- 托盘与定时任务共用**文件锁**和**暂停标志**，不会两套同时安装

安装：`./install.sh`  
卸载：`./uninstall.sh`（会删除 Applications 里的 app）  
日志：`~/Library/Logs/grok-bot-auto-updater/updater.log`

注意：真正安装更新时 Grok Bot 会短暂重启；「退出菜单栏」只关掉图标，**不会**停止 30 分钟定时检查（若要停更新请点「暂停自动更新」或运行卸载脚本）。
