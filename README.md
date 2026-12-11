# Grok Bot Auto Updater

Unofficial background updater for the **Grok Bot** macOS desktop app.

It watches the official Cursor/Grok Bot update feed, downloads the zip when a newer version is published, verifies the Developer ID signature (Team ID `DCNK4UB866`, bundle id `com.anysphere.sand`), backs up the current app, replaces `/Applications/Grok Bot.app`, and relaunches it.

**No GUI clicking.** Works while the screen is locked, as long as the macOS user session is logged in.

> Not affiliated with Anysphere / Cursor / xAI. Use at your own risk.

## Why

On a headless Mac mini used as a "cloud host", Grok Bot often downloads updates but still waits for a manual **Restart to update** click. Idle auto-install may never fire while the bot stays connected. This tool installs the official package without Screens / remote desktop.

## Requirements

- macOS Apple Silicon (`darwin-arm64`)
- Python 3.9+ (system Python is fine)
- User logged in (FileVault unlock completed)
- Write access to `/Applications` (admin users typically have this)

## Install

```bash
cd ~/grok-bot-auto-updater
./install.sh
```

This installs a LaunchAgent that runs every **30 minutes**, and once at login:

`com.xinli.grok-bot-auto-updater`

Logs: `~/Library/Logs/grok-bot-auto-updater/updater.log`  
State / backups: `~/Library/Application Support/grok-bot-auto-updater/`

### Manual check / one-shot update

```bash
python3 grok_bot_updater.py --check-only
python3 grok_bot_updater.py --verbose
```

## Uninstall

```bash
./uninstall.sh
```

## How it works

1. Read `CFBundleShortVersionString` from `/Applications/Grok Bot.app`.
2. `GET https://api2.cursor.sh/updates/api/update/darwin-arm64/sand/{version}/stable`
3. If `name` is newer, download `url` (official zip).
4. Unzip, `codesign --verify --deep --strict`, check Team ID + bundle id, `spctl --assess`.
5. Copy current app to a backup folder (keeps last 3).
6. Quit Grok Bot (AppleScript quit, then SIGTERM if needed).
7. Replace the app, clear quarantine xattr, launch with `open -a`.
8. Confirm `desktop-status.json` `appVersion` (and prefer `signedIn: true`). On failure, restore backup and relaunch.

## Risks / limits

- **Brief disconnect**: while the app restarts, connected computers / bots drop for a short time.
- **FileVault**: after a full reboot, this LaunchAgent cannot run until you unlock the user session. It does not change FileVault or auto-login.
- **Unofficial**: if Anysphere changes the feed URL, zip layout, or signing, the updater will abort (and keep / restore the old app).
- **Only arm64** stable feed is wired in this version.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Xin Li.

## 中文说明

这是给 Mac mini 上 **Grok Bot** 桌面客户端用的非官方自动更新工具：定时查询官方更新源，下载官方 zip，校验 Apple Developer ID 签名后替换 `/Applications/Grok Bot.app` 并重新打开。不需要 Screens 远程点「更新」。

安装：`./install.sh`（LaunchAgent **每 30 分钟**跑一次）  
卸载：`./uninstall.sh`  
日志：`~/Library/Logs/grok-bot-auto-updater/updater.log`

注意：更新时 Grok Bot 会短暂重启；整机重启后若停在 FileVault 解锁界面，本程序也要等用户登录后才会运行。
