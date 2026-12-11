#!/usr/bin/env python3
"""Grok Bot Auto Updater — download, verify, and install official desktop updates.

No GUI clicking. Uses the public update feed and Developer ID signature checks.
MIT License. Copyright (c) 2026 Xin Li.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import logging
import os
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional, Tuple

APP_PATH = Path("/Applications/Grok Bot.app")
BUNDLE_ID = "com.anysphere.sand"
TEAM_ID = "DCNK4UB866"
FEED_TMPL = (
    "https://api2.cursor.sh/updates/api/update/darwin-arm64/sand/{version}/stable"
)
STATUS_PATH = Path.home() / "Library/Application Support/Grok Bot/desktop-status.json"
DEFAULT_STATE_DIR = Path.home() / "Library/Application Support/grok-bot-auto-updater"
DEFAULT_LOG_DIR = Path.home() / "Library/Logs/grok-bot-auto-updater"
USER_AGENT = (
    "grok-bot-auto-updater/1.1 "
    "(+https://github.com/BluePandaLi/grok-bot-auto-updater)"
)
LOCK_NAME = "updater.lock"
PAUSE_NAME = "paused"
STATUS_NAME = "status.json"


def now_iso() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def setup_logging(log_dir: Path, verbose: bool) -> None:
    log_dir.mkdir(parents=True, exist_ok=True)
    log_file = log_dir / "updater.log"
    level = logging.DEBUG if verbose else logging.INFO
    fmt = logging.Formatter("%(asctime)s %(levelname)s %(message)s")
    root = logging.getLogger()
    root.setLevel(level)
    root.handlers.clear()
    fh = logging.FileHandler(log_file, encoding="utf-8")
    fh.setFormatter(fmt)
    fh.setLevel(level)
    sh = logging.StreamHandler(sys.stdout)
    sh.setFormatter(fmt)
    sh.setLevel(level)
    root.addHandler(fh)
    root.addHandler(sh)


def run(
    cmd: list,
    check: bool = True,
    timeout: Optional[int] = None,
) -> subprocess.CompletedProcess:
    logging.debug("run: %s", " ".join(str(c) for c in cmd))
    return subprocess.run(
        cmd,
        check=check,
        capture_output=True,
        text=True,
        timeout=timeout,
    )


def read_app_version(app_path: Path = APP_PATH) -> str:
    plist = app_path / "Contents" / "Info.plist"
    if not plist.exists():
        raise FileNotFoundError(f"App not found: {app_path}")
    out = run(
        [
            "/usr/libexec/PlistBuddy",
            "-c",
            "Print :CFBundleShortVersionString",
            str(plist),
        ]
    ).stdout.strip()
    if not out:
        raise RuntimeError("Could not read CFBundleShortVersionString")
    return out


def parse_version(v: str) -> Tuple[int, ...]:
    parts = []
    for p in v.strip().split("."):
        num = ""
        for ch in p:
            if ch.isdigit():
                num += ch
            else:
                break
        parts.append(int(num) if num else 0)
    return tuple(parts) if parts else (0,)


def version_newer(candidate: str, current: str) -> bool:
    return parse_version(candidate) > parse_version(current)


def pause_path(state_dir: Path) -> Path:
    return state_dir / PAUSE_NAME


def status_path(state_dir: Path) -> Path:
    return state_dir / STATUS_NAME


def is_paused(state_dir: Path) -> bool:
    return pause_path(state_dir).exists()


def set_paused(state_dir: Path, paused: bool) -> None:
    state_dir.mkdir(parents=True, exist_ok=True)
    p = pause_path(state_dir)
    if paused:
        p.write_text(now_iso() + "\n", encoding="utf-8")
    elif p.exists():
        p.unlink()
    write_status(
        state_dir,
        {
            "paused": paused,
            "lastMessage": "自动更新已暂停" if paused else "自动更新已恢复",
        },
    )


def load_status(state_dir: Path) -> dict:
    path = status_path(state_dir)
    data: dict = {}
    if path.exists():
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except Exception:
            data = {}
    if not isinstance(data, dict):
        data = {}
    data["paused"] = is_paused(state_dir)
    return data


def write_status(state_dir: Path, patch: dict) -> dict:
    state_dir.mkdir(parents=True, exist_ok=True)
    data = load_status(state_dir)
    data.update(patch)
    data["paused"] = is_paused(state_dir)
    data["updatedAt"] = now_iso()
    try:
        if APP_PATH.exists():
            data.setdefault("installedVersion", read_app_version())
    except Exception:
        pass
    tmp = status_path(state_dir).with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp.replace(status_path(state_dir))
    return data


class UpdateLock:
    """Exclusive lock so LaunchAgent and the tray never install at once."""

    def __init__(self, state_dir: Path):
        self.path = state_dir / LOCK_NAME
        self.fd: Optional[int] = None

    def acquire(self, blocking: bool = False) -> bool:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.fd = os.open(str(self.path), os.O_CREAT | os.O_RDWR, 0o644)
        flags = fcntl.LOCK_EX | (0 if blocking else fcntl.LOCK_NB)
        try:
            fcntl.flock(self.fd, flags)
        except BlockingIOError:
            os.close(self.fd)
            self.fd = None
            return False
        os.ftruncate(self.fd, 0)
        os.write(self.fd, f"{os.getpid()} {now_iso()}\n".encode())
        return True

    def release(self) -> None:
        if self.fd is None:
            return
        try:
            fcntl.flock(self.fd, fcntl.LOCK_UN)
        finally:
            os.close(self.fd)
            self.fd = None


def fetch_update_info(current_version: str) -> Optional[dict]:
    url = FEED_TMPL.format(version=current_version)
    logging.info("Checking update feed for %s", current_version)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            status = getattr(resp, "status", 200)
            body = resp.read()
            if status == 204 or not body:
                logging.info("No update available (empty feed)")
                return None
            data = json.loads(body.decode("utf-8"))
    except urllib.error.HTTPError as e:
        if e.code in (204, 404):
            logging.info("No update available (HTTP %s)", e.code)
            return None
        raise
    name = data.get("name")
    download_url = data.get("url")
    if not name or not download_url:
        logging.warning("Unexpected feed payload keys: %s", sorted(data.keys()))
        return None
    logging.info("Feed offers %s", name)
    return {"name": name, "url": download_url}


def download_file(url: str, dest: Path) -> None:
    logging.info("Downloading update zip")
    dest.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=600) as resp, open(dest, "wb") as out:
        shutil.copyfileobj(resp, out, length=1024 * 1024)
    size = dest.stat().st_size
    logging.info("Downloaded %s bytes to %s", size, dest)


def find_app_in_dir(root: Path) -> Path:
    direct = root / "Grok Bot.app"
    if direct.exists():
        return direct
    matches = list(root.rglob("Grok Bot.app"))
    if not matches:
        raise RuntimeError("Downloaded zip did not contain Grok Bot.app")
    matches.sort(key=lambda p: len(p.parts))
    return matches[0]


def codesign_info(app_path: Path) -> dict:
    cp = run(["codesign", "-dv", "--verbose=2", str(app_path)], check=False)
    text = (cp.stderr or "") + "\n" + (cp.stdout or "")
    info = {}
    for line in text.splitlines():
        if line.startswith("Identifier="):
            info["identifier"] = line.split("=", 1)[1].strip()
        elif line.startswith("TeamIdentifier="):
            info["team"] = line.split("=", 1)[1].strip()
    return info


def verify_app(app_path: Path) -> None:
    logging.info("Verifying signature of %s", app_path)
    run(["codesign", "--verify", "--deep", "--strict", str(app_path)], timeout=120)
    info = codesign_info(app_path)
    if info.get("identifier") != BUNDLE_ID:
        raise RuntimeError(
            f"Bundle id mismatch: got {info.get('identifier')!r}, want {BUNDLE_ID!r}"
        )
    if info.get("team") != TEAM_ID:
        raise RuntimeError(
            f"TeamIdentifier mismatch: got {info.get('team')!r}, want {TEAM_ID!r}"
        )
    sp = run(
        ["spctl", "--assess", "--type", "execute", "-v", str(app_path)],
        check=False,
        timeout=120,
    )
    sp_text = ((sp.stderr or "") + "\n" + (sp.stdout or "")).strip()
    if sp.returncode != 0:
        raise RuntimeError(f"Gatekeeper assessment failed: {sp_text}")
    logging.info(
        "Signature OK (team=%s, id=%s); Gatekeeper: %s",
        TEAM_ID,
        BUNDLE_ID,
        sp_text.replace("\n", " | "),
    )


def app_running() -> bool:
    cp = run(
        ["pgrep", "-f", "/Applications/Grok Bot.app/Contents/MacOS/Grok Bot"],
        check=False,
    )
    return cp.returncode == 0 and bool(cp.stdout.strip())


def quit_app(timeout_sec: int = 45) -> None:
    if not app_running():
        logging.info("Grok Bot is not running")
        return
    logging.info("Quitting Grok Bot gracefully")
    run(
        ["osascript", "-e", 'tell application "Grok Bot" to quit'],
        check=False,
        timeout=30,
    )
    deadline = time.time() + timeout_sec
    while time.time() < deadline:
        if not app_running():
            logging.info("Grok Bot quit")
            return
        time.sleep(1)
    logging.warning("Graceful quit timed out; sending SIGTERM")
    run(
        [
            "pkill",
            "-TERM",
            "-f",
            "/Applications/Grok Bot.app/Contents/MacOS/Grok Bot",
        ],
        check=False,
    )
    deadline = time.time() + 15
    while time.time() < deadline:
        if not app_running():
            logging.info("Grok Bot terminated")
            return
        time.sleep(1)
    raise RuntimeError("Could not quit Grok Bot")


def launch_app() -> None:
    logging.info("Launching Grok Bot")
    run(["open", "-a", str(APP_PATH)], check=True)


def read_status() -> dict:
    if not STATUS_PATH.exists():
        return {}
    try:
        data = json.loads(STATUS_PATH.read_text(encoding="utf-8"))
    except Exception as e:
        logging.warning("Could not read desktop-status.json: %s", e)
        return {}
    safe = {}
    for k in ("appVersion", "signedIn", "pid", "startedAtMs", "version"):
        if k in data:
            safe[k] = data[k]
    return safe


def wait_for_status(expected_version: str, timeout_sec: int = 120) -> dict:
    deadline = time.time() + timeout_sec
    last: dict = {}
    while time.time() < deadline:
        last = read_status()
        ver = str(last.get("appVersion") or "")
        if ver == expected_version and last.get("signedIn") is True:
            return last
        time.sleep(2)
    return last


def backup_app(state_dir: Path, version: str) -> Path:
    backups = state_dir / "backups"
    backups.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    dest = backups / f"Grok Bot.app.{version}.{stamp}.bak"
    if dest.exists():
        shutil.rmtree(dest)
    logging.info("Backing up current app to %s", dest)
    shutil.copytree(APP_PATH, dest, symlinks=True)
    existing = sorted(
        backups.glob("Grok Bot.app.*.bak"),
        key=lambda p: p.stat().st_mtime,
        reverse=True,
    )
    for old in existing[3:]:
        logging.info("Removing old backup %s", old.name)
        shutil.rmtree(old, ignore_errors=True)
    return dest


def replace_app(new_app: Path) -> None:
    logging.info("Replacing %s", APP_PATH)
    if APP_PATH.exists():
        shutil.rmtree(APP_PATH)
    shutil.copytree(new_app, APP_PATH, symlinks=True)
    run(["xattr", "-dr", "com.apple.quarantine", str(APP_PATH)], check=False)


def restore_backup(backup: Path) -> None:
    logging.error("Restoring backup from %s", backup)
    if APP_PATH.exists():
        shutil.rmtree(APP_PATH)
    shutil.copytree(backup, APP_PATH, symlinks=True)
    run(["xattr", "-dr", "com.apple.quarantine", str(APP_PATH)], check=False)


def install_update(download_url: str, new_version: str, state_dir: Path) -> dict:
    state_dir.mkdir(parents=True, exist_ok=True)
    (state_dir / "tmp").mkdir(parents=True, exist_ok=True)
    current = read_app_version()
    write_status(
        state_dir,
        {
            "running": True,
            "lastResult": "installing",
            "lastMessage": f"正在安装 {new_version}…",
            "feedVersion": new_version,
            "installedVersion": current,
        },
    )
    backup = backup_app(state_dir, current)
    work = Path(tempfile.mkdtemp(prefix="grokbot-upd-", dir=str(state_dir / "tmp")))
    try:
        zip_path = work / "update.zip"
        extract_dir = work / "extract"
        extract_dir.mkdir()
        download_file(download_url, zip_path)
        logging.info("Extracting zip")
        run(["unzip", "-q", str(zip_path), "-d", str(extract_dir)], timeout=300)
        new_app = find_app_in_dir(extract_dir)
        extracted_ver = read_app_version(new_app)
        if extracted_ver != new_version:
            logging.warning(
                "Feed name %s != extracted version %s; using extracted",
                new_version,
                extracted_ver,
            )
            new_version = extracted_ver
        verify_app(new_app)
        quit_app()
        try:
            replace_app(new_app)
            verify_app(APP_PATH)
            installed = read_app_version()
            if installed != new_version:
                raise RuntimeError(
                    f"Installed version {installed!r} != expected {new_version!r}"
                )
            launch_app()
            status = wait_for_status(new_version)
            logging.info(
                "Post-update status: appVersion=%s signedIn=%s",
                status.get("appVersion"),
                status.get("signedIn"),
            )
            if status.get("appVersion") != new_version:
                raise RuntimeError(
                    "desktop-status appVersion is "
                    f"{status.get('appVersion')!r}, expected {new_version!r}"
                )
            result = {
                "ok": True,
                "from": current,
                "to": new_version,
                "signedIn": status.get("signedIn"),
                "backup": str(backup),
            }
            (state_dir / "last-success.json").write_text(
                json.dumps(result, indent=2) + "\n", encoding="utf-8"
            )
            return result
        except Exception:
            logging.exception("Install failed; rolling back")
            try:
                quit_app(timeout_sec=20)
            except Exception:
                pass
            restore_backup(backup)
            try:
                launch_app()
            except Exception:
                logging.exception("Failed to relaunch after rollback")
            raise
    finally:
        shutil.rmtree(work, ignore_errors=True)


def refresh_installed_status(state_dir: Path) -> dict:
    try:
        ver = read_app_version()
    except Exception as e:
        return write_status(
            state_dir,
            {
                "installedVersion": None,
                "lastError": str(e),
                "lastResult": "error",
                "lastMessage": f"无法读取 Grok Bot 版本: {e}",
            },
        )
    desk = read_status()
    return write_status(
        state_dir,
        {
            "installedVersion": ver,
            "signedIn": desk.get("signedIn"),
            "running": False,
        },
    )


def main(argv: Optional[list] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Grok Bot auto updater (official feed + signature checks)"
    )
    parser.add_argument(
        "--check-only",
        action="store_true",
        help="Only query the feed; do not install",
    )
    parser.add_argument(
        "--force-install",
        action="store_true",
        help="Install from feed even if version compare is inconclusive",
    )
    parser.add_argument(
        "--status",
        action="store_true",
        help="Print tray status.json and exit",
    )
    parser.add_argument(
        "--set-paused",
        choices=("true", "false"),
        help="Pause or resume automatic updates",
    )
    parser.add_argument(
        "--ignore-pause",
        action="store_true",
        help="Run even when paused (used by tray 'Check Now')",
    )
    parser.add_argument("--state-dir", default=str(DEFAULT_STATE_DIR))
    parser.add_argument("--log-dir", default=str(DEFAULT_LOG_DIR))
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args(argv)

    state_dir = Path(args.state_dir)
    state_dir.mkdir(parents=True, exist_ok=True)

    if args.set_paused is not None:
        setup_logging(Path(args.log_dir), args.verbose)
        set_paused(state_dir, args.set_paused == "true")
        print(json.dumps(load_status(state_dir), indent=2, ensure_ascii=False))
        return 0

    if args.status:
        data = refresh_installed_status(state_dir)
        print(json.dumps(data, indent=2, ensure_ascii=False))
        return 0

    setup_logging(Path(args.log_dir), args.verbose)
    logging.info("grok-bot-auto-updater starting")

    lock = UpdateLock(state_dir)
    if not lock.acquire(blocking=False):
        msg = "另一个更新进程正在运行"
        logging.info(msg)
        write_status(
            state_dir,
            {
                "lastResult": "busy",
                "lastMessage": msg,
                "lastCheckAt": now_iso(),
                "lastCheckOk": True,
                "running": True,
            },
        )
        print(json.dumps({"ok": True, "busy": True, "message": msg}, ensure_ascii=False))
        return 0

    try:
        if is_paused(state_dir) and not args.ignore_pause and not args.check_only:
            msg = "自动更新已暂停，跳过"
            logging.info(msg)
            write_status(
                state_dir,
                {
                    "lastResult": "paused",
                    "lastMessage": msg,
                    "lastCheckAt": now_iso(),
                    "lastCheckOk": True,
                    "running": False,
                    "paused": True,
                },
            )
            print(json.dumps({"ok": True, "paused": True, "message": msg}, ensure_ascii=False))
            return 0

        write_status(
            state_dir,
            {
                "running": True,
                "lastResult": "checking",
                "lastMessage": "正在检查更新…",
                "lastCheckAt": now_iso(),
            },
        )

        current = read_app_version()
        if args.check_only:
            info = fetch_update_info(current)
            result = {"installed": current, "update": info}
            write_status(
                state_dir,
                {
                    "installedVersion": current,
                    "feedVersion": None if not info else info.get("name"),
                    "lastResult": (
                        "update_available" if info and version_newer(info["name"], current) else "up_to_date"
                    ),
                    "lastMessage": (
                        f"发现新版本 {info['name']}"
                        if info and version_newer(info["name"], current)
                        else "已是最新"
                    ),
                    "lastCheckAt": now_iso(),
                    "lastCheckOk": True,
                    "running": False,
                    "lastError": None,
                },
            )
            print(json.dumps(result, indent=2))
            return 0

        info = fetch_update_info(current)
        if not info:
            write_status(
                state_dir,
                {
                    "installedVersion": current,
                    "feedVersion": None,
                    "lastResult": "up_to_date",
                    "lastMessage": "已是最新",
                    "lastCheckAt": now_iso(),
                    "lastCheckOk": True,
                    "running": False,
                    "lastError": None,
                },
            )
            logging.info("Nothing to do")
            print(json.dumps({"ok": True, "updated": False, "version": current}))
            return 0
        if not args.force_install and not version_newer(info["name"], current):
            write_status(
                state_dir,
                {
                    "installedVersion": current,
                    "feedVersion": info["name"],
                    "lastResult": "up_to_date",
                    "lastMessage": "已是最新",
                    "lastCheckAt": now_iso(),
                    "lastCheckOk": True,
                    "running": False,
                    "lastError": None,
                },
            )
            logging.info("Already up to date (%s)", current)
            print(
                json.dumps(
                    {
                        "ok": True,
                        "updated": False,
                        "version": current,
                        "feed": info["name"],
                    }
                )
            )
            return 0
        result = install_update(info["url"], info["name"], state_dir)
        result["updated"] = True
        write_status(
            state_dir,
            {
                "installedVersion": result.get("to", current),
                "feedVersion": result.get("to"),
                "lastResult": "updated",
                "lastMessage": f"已更新到 {result.get('to')}",
                "lastCheckAt": now_iso(),
                "lastCheckOk": True,
                "running": False,
                "lastError": None,
                "lastSuccessAt": now_iso(),
            },
        )
        print(json.dumps(result, indent=2))
        return 0
    except Exception as e:
        logging.exception("Updater failed: %s", e)
        try:
            ver = read_app_version() if APP_PATH.exists() else None
        except Exception:
            ver = None
        write_status(
            state_dir,
            {
                "installedVersion": ver,
                "lastResult": "error",
                "lastMessage": f"失败: {e}",
                "lastCheckAt": now_iso(),
                "lastCheckOk": False,
                "running": False,
                "lastError": str(e),
            },
        )
        print(json.dumps({"ok": False, "error": str(e)}))
        return 1
    finally:
        # Clear running unless another process holds the lock next.
        try:
            st = load_status(state_dir)
            if st.get("running") and st.get("lastResult") == "checking":
                write_status(state_dir, {"running": False})
            elif st.get("lastResult") not in ("installing",):
                write_status(state_dir, {"running": False})
        except Exception:
            pass
        lock.release()


if __name__ == "__main__":
    sys.exit(main())
