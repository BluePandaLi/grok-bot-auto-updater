# Grok Bot Keeper

Keep **Grok Bot** online on macOS — and keep it up to date. Menu bar companion ordinary people can use.

**Keepalive** relaunches Grok Bot if it crashes or its recorded pid no longer matches the live process. **Auto-update** watches the official Cursor/Grok Bot feed, downloads the zip when a newer version is published, verifies the Developer ID signature (Team ID `DCNK4UB866`, bundle id `com.anysphere.sand`), backs up the current app, replaces `/Applications/Grok Bot.app`, and relaunches it.

> Not affiliated with Anysphere / Cursor / xAI. Use at your own risk.

## Features

- Installs like a normal Mac app to **`/Applications/Grok Bot Keeper.app`**
- **Menu bar icon** titled **GK↑** — version, online status, last update check, pause/resume, check now, open logs. If the menu bar is crowded, macOS may tuck it under the overflow chevron (`«`); hold ⌘ and drag icons to reorder
- **Update LaunchAgent** every **30 minutes** (+ at login)
- **Keepalive LaunchAgent** every **60 seconds** — relaunch after crash or a pid that no longer matches
- Shared **file lock** so tray, updater, and keepalive never fight an install
- Separate **pause** flags for auto-update vs keepalive
- Signature + Gatekeeper checks before replace; rollback on failure
- Written in **Swift** (CLI + menu bar); no Python required

## Requirements

- macOS Apple Silicon (`darwin-arm64`)
- Command Line Tools (`swiftc`, `iconutil`, Swift Package Manager)
- User logged in (FileVault unlock completed)
- Write access to `/Applications`

## Install

```bash
cd ~/grok-bot-keeper   # or wherever you cloned the repo
./install.sh
```

This will:

1. Build `Grok Bot Keeper.app` (menu bar + embedded `grok-bot-keeper` CLI)
2. Install it to **`/Applications/Grok Bot Keeper.app`**
3. Install LaunchAgent `com.xinli.grok-bot-keeper` (update every 30 minutes)
4. Install LaunchAgent `com.xinli.grok-bot-keeper-keepalive` (every 60 seconds)
5. Install LaunchAgent `com.xinli.grok-bot-keeper-tray` (open the menu bar app at login)
6. Open the app now

After install you can open it from Launchpad / Applications like any other app.

### Menu bar controls

The menu follows the language in System Settings. If that language isn’t included, it stays in English. To override just this app: System Settings → General → Language & Region → the app list at the bottom.

| Item | What it does |
|------|----------------|
| Grok Bot *version* · online / not running | Installed version + whether the process is up |
| Last check | Time of the last **update** check |
| Check result | Short result (up to date / update available / failed / …) |
| Auto-check | Whether the 30-minute update job is active or paused |
| Check for updates now | Runs the updater once (ignores update-pause for this run) |
| Pause / resume auto-update | Pause flag for version updates only |
| Keepalive | Whether keepalive is on (every 60 seconds) |
| Pause / resume keepalive | Pause flag for crash relaunch |
| Check online now | Runs `--ensure-running` once |
| Open log | Opens `keeper.log` |
| Reveal in Finder | Reveals `/Applications/Grok Bot Keeper.app` |
| Quit menu bar | Quits the tray icon until next login (scheduled jobs keep running) |

### Keepalive behavior

Every 60 seconds, `--ensure-running` checks:

1. **Process gone** (crash / quit) → launch Grok Bot
2. **PID mismatch** in status vs live process → restart
3. A running process is left alone. `desktop-status.json` is written at launch, not as a heartbeat, so an old file does not mean the app is hung
4. Skips while an update/install holds the shared lock, or when keepalive is paused
5. **90s cooldown** between automatic relaunches (crash-loop guard)

Note: with keepalive on, intentionally quitting Grok Bot will also get it relaunched within about a minute. Use **Pause keepalive** if you want it to stay quit.

### Manual CLI

The updater binary lives inside the app bundle:

```bash
BIN="/Applications/Grok Bot Keeper.app/Contents/MacOS/grok-bot-keeper"

"$BIN" --check-only
"$BIN" --verbose
"$BIN" --status
"$BIN" --ensure-running
"$BIN" --set-paused true
"$BIN" --set-paused false
"$BIN" --set-keepalive true    # enable keepalive
"$BIN" --set-keepalive false   # pause keepalive
"$BIN" --ensure-running         # relaunch only if the process is gone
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

Logs: `~/Library/Logs/grok-bot-keeper/keeper.log`  
State / backups / `status.json`: `~/Library/Application Support/grok-bot-keeper/`

## Uninstall

```bash
./uninstall.sh
```

Removes LaunchAgents and deletes `/Applications/Grok Bot Keeper.app`.  
State and logs are left in place; delete manually for a full cleanup:

- `~/Library/Application Support/grok-bot-keeper`
- `~/Library/Logs/grok-bot-keeper`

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

---

# Grok Bot Keeper（中文）

让 Mac 上的 **Grok Bot** 保持在线，并自动更新。带有普通人也能用的**菜单栏托盘**。

**保活**：崩溃或状态文件里的 PID 已经对不上时自动重新拉起。**自动更新**：监视 Cursor / Grok Bot 官方更新源；发现新版本后下载 zip，校验 Developer ID 签名（Team ID `DCNK4UB866`，bundle id `com.anysphere.sand`），备份当前应用，替换 `/Applications/Grok Bot.app`，再重新启动。

> 与 Anysphere / Cursor / xAI 无关。使用风险自负。

## 功能

- 像普通 Mac 软件一样安装到 **`/Applications/Grok Bot Keeper.app`**
- 菜单栏图标标题 **GK↑**：版本、在线状态、上次更新检查、暂停/恢复、立即检查、打开日志。图标过多时可能收进 `«`；按住 ⌘ 可拖动排序
- **更新 LaunchAgent**：每 **30 分钟**检查一次（登录时也会跑）
- **保活 LaunchAgent**：每 **60 秒**检查一次——崩溃或 PID 对不上时重新拉起
- 托盘、更新任务、保活共用**文件锁**，不会同时安装
- **自动更新**与**保活**可分别暂停
- 替换前做签名与 Gatekeeper 校验；失败则回滚
- 全套 **Swift** 实现（CLI + 菜单栏），不再依赖 Python

## 环境要求

- macOS Apple Silicon（`darwin-arm64`）
- Command Line Tools（`swiftc`、`iconutil`、Swift Package Manager）
- 用户已登录（FileVault 解锁完成）
- 对 `/Applications` 有写权限

## 安装

```bash
cd ~/grok-bot-keeper   # 或你克隆仓库的路径
./install.sh
```

安装脚本会：

1. 编译 `Grok Bot Keeper.app`（菜单栏 + 内嵌 `grok-bot-keeper` CLI）
2. 安装到 **`/Applications/Grok Bot Keeper.app`**
3. 安装 LaunchAgent `com.xinli.grok-bot-keeper`（每 30 分钟更新检查）
4. 安装 LaunchAgent `com.xinli.grok-bot-keeper-keepalive`（每 60 秒保活）
5. 安装 LaunchAgent `com.xinli.grok-bot-keeper-tray`（登录时打开菜单栏）
6. 立即打开应用

装好后可从启动台 / 应用程序里打开，和其他软件一样。

### 菜单栏操作

菜单语言跟随系统设置。没有收录的语言会显示英文。若只改这个 App：系统设置 → 通用 → 语言与地区，在下方的应用程序列表里指定。

| 菜单项 | 作用 |
|------|------|
| Grok Bot *版本* · 在线 / 未运行 | 已安装版本 + 进程是否在跑 |
| 上次检查 | 最近一次**更新检查**的时间 |
| 检查结果 | 简短结果（已是最新 / 有更新 / 失败 / …） |
| 自动检查 | 30 分钟更新任务是否开启或已暂停 |
| 立即检查更新 | 立刻跑一次更新（本次忽略「暂停自动更新」） |
| 暂停 / 恢复自动更新 | 只影响版本更新 |
| 保活 | 保活是否开启（每 60 秒） |
| 暂停 / 恢复保活 | 只影响崩溃后的拉起 |
| 立即检查在线 | 立刻跑一次 `--ensure-running` |
| 打开日志 | 打开 `keeper.log` |
| 在 Finder 中显示 | 显示 `/Applications/Grok Bot Keeper.app` |
| 退出菜单栏 | 关掉托盘图标直到下次登录（定时任务仍继续） |

### 保活行为

每 60 秒执行 `--ensure-running`，逻辑如下：

1. **进程不在**（崩溃 / 退出）→ 启动 Grok Bot
2. **PID 不一致**（状态文件与真实进程对不上）→ 重启
3. 进程还在就不动。`desktop-status.json` 只在启动时写入，不是心跳，文件变旧不代表应用卡死
4. 更新/安装占用共享锁，或保活已暂停时 → 跳过
5. 两次自动拉起之间有 **90 秒冷却**（防崩溃循环）

注意：保活开启时，你手动退出 Grok Bot，大约一分钟内也会被拉回来。若要保持关闭，请先点**暂停保活**。

### 命令行

更新程序在 app 包内：

```bash
BIN="/Applications/Grok Bot Keeper.app/Contents/MacOS/grok-bot-keeper"

"$BIN" --check-only
"$BIN" --verbose
"$BIN" --status
"$BIN" --ensure-running
"$BIN" --set-paused true
"$BIN" --set-paused false
"$BIN" --set-keepalive true    # 开启保活
"$BIN" --set-keepalive false   # 暂停保活
"$BIN" --ensure-running         # 仅在进程不在时拉起
```

重新编译并安装：

```bash
./install.sh
```

仅开发编译（产物留在仓库目录，不拷到 `/Applications`）：

```bash
./tray/build_app.sh
```

单元测试：

```bash
swift test
```

日志：`~/Library/Logs/grok-bot-keeper/keeper.log`  
状态 / 备份 / `status.json`：`~/Library/Application Support/grok-bot-keeper/`

## 卸载

```bash
./uninstall.sh
```

会移除 LaunchAgent，并删除 `/Applications/Grok Bot Keeper.app`。  
状态与日志不会自动删除；彻底清理请手动删：

- `~/Library/Application Support/grok-bot-keeper`
- `~/Library/Logs/grok-bot-keeper`

## 工作原理

1. 读取 `/Applications/Grok Bot.app` 的 `CFBundleShortVersionString`
2. 请求 `GET https://api2.cursor.sh/updates/api/update/darwin-arm64/sand/{version}/stable`
3. 若 `name` 更新，则下载官方 zip（`url`）
4. 解压后执行 `codesign --verify --deep --strict`，校验 Team ID 与 bundle id，再跑 `spctl --assess`
5. 备份当前应用（最多保留 3 份）
6. 退出 Grok Bot（先 AppleScript，必要时 SIGTERM）
7. 替换应用、清除隔离属性，用 `open -a` 启动
8. 确认 `desktop-status.json` 的 `appVersion`（并尽量要求 `signedIn: true`）；失败则回滚并重启

托盘只**调度**内嵌 Swift CLI，本身不负责下载或替换 Grok Bot。

## 风险与限制

- **短暂断连**：更新或保活重启时，已连接的电脑 / bot 会短时间掉线
- **主动退出**：保活开启时会再次拉起，除非先暂停保活
- **FileVault**：整机重启后，需解锁用户会话，LaunchAgent 才会运行
- **非官方**：若官方更改 feed、zip 结构或签名，更新会中止并保留/恢复旧版
- 当前只接了 **arm64** stable 源
- 本工具为本地 **ad-hoc 签名**；首次打开时 Gatekeeper 可能提示允许

## 许可证

MIT — 见 [LICENSE](LICENSE)。Copyright (c) 2026 Xin Li.
