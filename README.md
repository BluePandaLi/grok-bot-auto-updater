# Grok Bot Auto Updater

Unofficial background updater for the **Grok Bot** macOS desktop app, with a **menu bar tray** ordinary people can use.

It watches the official Cursor/Grok Bot update feed, downloads the zip when a newer version is published, verifies the Developer ID signature (Team ID `DCNK4UB866`, bundle id `com.anysphere.sand`), backs up the current app, replaces `/Applications/Grok Bot.app`, and relaunches it.

It can also **keep Grok Bot online**: if the app crashes or stops updating its status for too long, a keepalive job relaunches it.

> Not affiliated with Anysphere / Cursor / xAI. Use at your own risk.

## Features

- Installs like a normal Mac app to **`/Applications/Grok Bot Updater.app`**
- **Menu bar icon** titled **GB↑** (teal circle + up arrow) — see version, last check, pause/resume, check now, open logs. If the menu bar is crowded, macOS may tuck it under the overflow chevron (`«`); hold ⌘ and drag icons to reorder.
- **Update LaunchAgent** every **30 minutes** (+ at login)
- **Keepalive LaunchAgent** every **60 seconds** — relaunch after crash or unresponsive status
- Shared **file lock** so tray, updater, and keepalive never fight an install
- Separate **pause** flags for auto-update vs keepalive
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
3. Install LaunchAgent `com.xinli.grok-bot-auto-updater` (update every 30 minutes)
4. Install LaunchAgent `com.xinli.grok-bot-auto-updater-keepalive` (every 60 seconds)
5. Install LaunchAgent `com.xinli.grok-bot-auto-updater-tray` (open the menu bar app at login)
6. Open the app now

After install you can open it from Launchpad / Applications like any other app.

### Menu bar controls

| Item | What it does |
|------|----------------|
| Grok Bot *version* | Current installed version |
| 状态：在线 / 未运行 | Whether Grok Bot process is up |
| 上次检查 / last check | Time + result (最新 / 有更新 / 失败 / 安装中) |
| 自动检查 | Shows whether the 30‑minute update job is active or paused |
| 立即检查更新 | Runs the updater now (ignores update-pause for this one run) |
| 暂停/恢复自动更新 | Pause flag for version updates only |
| 保活 | Shows whether keepalive is active |
| 暂停/恢复保活 | Pause flag for crash/unresponsive relaunch |
| 立即检查在线 | Runs `--ensure-running` once now |
| 打开日志 | Opens `updater.log` |
| 在 Finder 中显示 | Reveals `/Applications/Grok Bot Updater.app` |
| 退出菜单栏 | Quits the tray icon until next login (scheduled jobs keep running) |

### Keepalive behavior

Every 60 seconds, `--ensure-running` checks:

1. **Process gone** (crash / quit) → launch Grok Bot
2. **Unresponsive** — `desktop-status.json` not modified for **10 minutes** while the process is still up → force-quit and relaunch
3. **PID mismatch** in status vs live process → restart
4. Skips while an update/install holds the shared lock, or when keepalive is paused
5. **90s cooldown** between automatic relaunches (crash-loop guard)

Note: with keepalive on, intentionally quitting Grok Bot will also get it relaunched within about a minute. Use **暂停保活** if you want it to stay quit.

### Manual CLI

The updater binary lives inside the app bundle:

```bash
BIN="/Applications/Grok Bot Updater.app/Contents/MacOS/grok-bot-updater"

"$BIN" --check-only
"$BIN" --verbose
"$BIN" --status
"$BIN" --ensure-running
"$BIN" --set-paused true
"$BIN" --set-paused false
"$BIN" --set-keepalive true    # enable keepalive
"$BIN" --set-keepalive false   # pause keepalive
"$BIN" --unresponsive-sec 600  # with --ensure-running
```

Rebuild + reinstall:

```bash
./install.sh
```

Dev-only build (staging app in the repo, not copied to `/Applications`):

```bash
./tray/build_app.sh
```

Unit tests:

```bash
swift test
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

- **Brief disconnect**: while Grok Bot restarts (update or keepalive), connected computers / bots drop for a short time.
- **Intentional quit**: keepalive will bring Grok Bot back unless you pause keepalive.
- **FileVault**: after a full reboot, agents cannot run until you unlock the user session.
- **Unofficial**: if Anysphere changes the feed URL, zip layout, or signing, the updater will abort (and keep / restore the old app).
- **Only arm64** stable feed is wired in this version.
- The updater app is **ad-hoc signed** (local). Gatekeeper may ask you to allow it the first time.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Xin Li.

## 中文说明

这是给 Mac 上 **Grok Bot** 桌面客户端用的非官方自动更新工具，并带有**菜单栏托盘**：

- 安装后会出现在 **`/Applications/Grok Bot Updater.app`**
- 每 30 分钟检查官方更新；每 **60 秒**保活（崩溃或长时间无响应则重新拉起）
- 「暂停自动更新」和「暂停保活」分开控制
- 想手动退出 Grok Bot 并保持关闭时，请先点「暂停保活」

安装：`./install.sh`  
卸载：`./uninstall.sh`  
日志：`~/Library/Logs/grok-bot-auto-updater/updater.log`
