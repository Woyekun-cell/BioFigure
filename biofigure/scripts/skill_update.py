"""Notify about stable BioFigure releases without modifying the installation."""
import argparse
from contextlib import closing
from http.client import HTTPException
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import threading
import time
import unicodedata
from urllib.request import Request, urlopen
from uuid import uuid4

from personal_style import default_path


ROOT = Path(__file__).resolve().parents[1]
REPO = "Woyekun-cell/BioFigure"
API = f"https://api.github.com/repos/{REPO}/releases/latest"
RELEASES = f"https://github.com/{REPO}/releases"
DAY = 86400
RETRY = 3600
LEASE = 60
VERSION = re.compile(r"v?([0-9]{1,8})\.([0-9]{1,8})\.([0-9]{1,8})")


def installed_version(root=ROOT):
    for line in (root / "manifest.yaml").read_text(encoding="utf-8").splitlines():
        if line.startswith("version:"):
            version = line.split(":", 1)[1].strip().strip("\"'")
            if VERSION.fullmatch(version):
                return version
    raise ValueError("Invalid BioFigure manifest version")


def _path(profile):
    profile = Path(profile or default_path()).expanduser()
    return profile.with_name(profile.stem + "-skill-updates.sqlite")


def _open(path):
    path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(path, timeout=0.2)
    try:
        conn.execute("""CREATE TABLE IF NOT EXISTS feed(id INTEGER PRIMARY KEY,
            tag TEXT, summary TEXT, checked REAL DEFAULT 0, due REAL DEFAULT 0,
            ticket TEXT, failed INTEGER DEFAULT 0, notified TEXT)""")
        conn.execute("INSERT OR IGNORE INTO feed(id) VALUES (1)")
        conn.commit()
        return conn
    except BaseException:
        conn.close()
        raise


def _state(path):
    if path.is_file():
        with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True, timeout=0.2)) as conn:
            conn.row_factory = sqlite3.Row
            row = conn.execute("SELECT * FROM feed WHERE id=1").fetchone()
            return dict(row) if row else {}
    return {}


def _reserve(path, force=False):
    """Reserve a bounded lease before starting work, including across processes."""
    now, ticket = time.time(), uuid4().hex
    if not force and _state(path).get("due", 0) > now:
        return None
    with closing(_open(path)) as conn, conn:
        changed = conn.execute("""UPDATE feed SET ticket=?, due=? WHERE id=1
            AND (due<=? OR (? AND ticket IS NULL))""", (ticket, now + LEASE, now, force))
        return ticket if changed.rowcount else None


def _fetch():
    request = Request(API, headers={"Accept": "application/vnd.github+json", "User-Agent": "BioFigure-release-check"})
    with urlopen(request, timeout=3) as response:
        payload = response.read(1024 * 1024 + 1)
    if len(payload) > 1024 * 1024:
        raise ValueError("Release response is too large")
    release = json.loads(payload)
    if not isinstance(release, dict) or release.get("draft") is not False or release.get("prerelease") is not False:
        raise ValueError("Expected a published stable release")
    tag = release.get("tag_name")
    if not isinstance(tag, str) or not VERSION.fullmatch(tag):
        raise ValueError("Invalid stable release tag")
    lines = []
    for raw in str(release.get("body") or release.get("name") or "").splitlines():
        line = "".join(c for c in raw if not unicodedata.category(c).startswith("C")).strip()
        if line and not line.startswith("#"):
            lines.append(line)
        if len(lines) == 4:
            break
    return tag, "\n".join(lines)[:700]


def _refresh(path, ticket):
    try:
        tag, summary = _fetch()
    except (OSError, ValueError, HTTPException):
        with closing(_open(path)) as conn, conn:
            conn.execute("UPDATE feed SET ticket=NULL, failed=1, due=? WHERE id=1 AND ticket=?",
                         (time.time() + RETRY, ticket))
        return
    now = time.time()
    with closing(_open(path)) as conn, conn:
        conn.execute("""UPDATE feed SET tag=?, summary=?, checked=?, due=?, ticket=NULL, failed=0
            WHERE id=1 AND ticket=?""", (tag, summary, now, now + DAY, ticket))


def _worker(path, ticket):
    # Cache failures cannot interrupt a gallery session or a drawing command.
    try:
        _refresh(path, ticket)
    except (OSError, sqlite3.Error):
        pass


def cached_status(profile=None, *, offline=False):
    installed = installed_version()
    try:
        state = _state(_path(profile))
    except (OSError, sqlite3.Error):
        state = {"failed": True}
    tag = state.get("tag")
    stale = bool(state.get("failed") or (state.get("checked") and time.time() - state["checked"] >= DAY))
    status = "offline" if state.get("failed") or offline else "unchecked"
    if tag and (match := VERSION.fullmatch(tag)):
        local = tuple(map(int, VERSION.fullmatch(installed).groups()))
        remote = tuple(map(int, match.groups()))
        status = "update_available" if remote > local else ("ahead" if local > remote else "current")
        if state.get("failed") and status != "update_available":
            status = "offline"
    return {"status": status, "installed": installed, "latest": tag, "summary": state.get("summary") or "",
            "url": f"{RELEASES}/tag/{tag}" if tag and VERSION.fullmatch(tag) else None,
            "stale": stale, "checked_at": state.get("checked") or None}


def check_release(profile=None):
    path = _path(profile)
    try:
        ticket = _reserve(path, force=True)
        if ticket:
            _refresh(path, ticket)
    except (OSError, sqlite3.Error):
        return dict(cached_status(profile, offline=True), stale=True)
    return cached_status(profile)


def _enabled():
    return os.getenv("BIOFIGURE_UPDATE_CHECK", "").lower() not in {"0", "false", "off", "no"}


def _take_notice(profile=None):
    status = cached_status(profile)
    if status["status"] != "update_available":
        return ""
    key = status["latest"]
    with closing(_open(_path(profile))) as conn, conn:
        changed = conn.execute("UPDATE feed SET notified=? WHERE id=1 AND (notified IS NULL OR notified<>?)",
                               (key, key))
    if not changed.rowcount:
        return ""
    summary = " ".join(status["summary"].split())[:240]
    return (f"BioFigure {status['latest']} 可用（本机 {status['installed']}）。{summary} "
            f"运行 biofigure update 查看升级方式。{status['url']}")


def gallery_status(profile=None, *, offline=False):
    status = cached_status(profile, offline=offline)
    if not _enabled():
        return dict(status, status="disabled", stale=False)
    if offline:
        return status
    path = _path(profile)
    try:
        if ticket := _reserve(path):
            threading.Thread(target=_worker, args=(path, ticket), daemon=True).start()
    except (OSError, sqlite3.Error, RuntimeError):
        pass
    return status


def notify_cli():
    """Only interactive terminals get notices. Never write into command stdout."""
    if not sys.stderr.isatty() or not _enabled():
        return
    path = _path(None)
    try:
        if notice := _take_notice():
            print(notice, file=sys.stderr)
        if ticket := _reserve(path):
            # The launcher execs the selected command, so a thread would disappear.
            subprocess.Popen([sys.executable, __file__, "--worker", ticket],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=os.name != "nt",
                             creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
    except (OSError, sqlite3.Error):
        pass


def install_guidance(tag, root=ROOT):
    def git(*args):
        proc = subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True, timeout=3,
                              env=dict(os.environ, GIT_OPTIONAL_LOCKS="0"))
        return proc.stdout.strip() if proc.returncode == 0 else None

    standalone = "从该版本发布页下载到临时目录，核对并保留自定义文件后更新宿主加载的 biofigure/，重新打开会话。"
    try:
        top = git("rev-parse", "--show-toplevel")
        if not top or Path(top).resolve() != root.resolve().parent:
            return standalone
        remote = (git("remote", "get-url", "origin") or "").lower().rstrip("/").removesuffix(".git")
        official = REPO.lower()
        clean = git("status", "--porcelain", "--untracked-files=normal")
        branch = git("symbolic-ref", "--quiet", "--short", "HEAD")
        if remote not in (f"https://github.com/{official}", f"git@github.com:{official}", f"ssh://git@github.com/{official}") or clean != "" or branch not in {"main", "master"}:
            return "当前为自定义、开发或有本地改动的工作区。请先审阅发布页与本地差异，在自己的分支合并所需更新。"
        return (f"在 {top} 目录依次运行 git fetch origin tag {tag} 和 git merge --ff-only {tag}，"
                "然后重开图库或宿主会话。")
    except (OSError, subprocess.TimeoutExpired, UnicodeError):
        return standalone


def main(argv=None):
    parser = argparse.ArgumentParser(description="Check the official stable Skill release and show its changes.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--cached", action="store_true", help="Read the last result without a network request")
    mode.add_argument("--notice", action="store_true", help="Print new release news once for an agent session")
    parser.add_argument("--json", action="store_true", help="Print machine-readable status")
    parser.add_argument("--worker", help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    if args.notice and args.json:
        parser.error("--notice is plain text; use --json for structured status")
    if args.worker:
        if re.fullmatch("[0-9a-f]{32}", args.worker) and _state(_path(None)).get("ticket") == args.worker:
            _worker(_path(None), args.worker)
        return 0
    if args.notice:
        if not _enabled():
            return 0
        try:
            path = _path(None)
            if ticket := _reserve(path):
                _refresh(path, ticket)
            if notice := _take_notice():
                print(notice)
        except (OSError, sqlite3.Error):
            pass
        return 0
    result = cached_status() if args.cached else check_release()
    if result["status"] == "update_available":
        result["guidance"] = install_guidance(result["latest"])
    if args.json:
        print(json.dumps(result, ensure_ascii=False))
    else:
        print(f"本机 BioFigure {result['installed']}")
        if result["latest"]:
            print("已知正式版 " + result["latest"] + ("（上次检查的缓存）" if result["stale"] or args.cached else ""))
        if result["status"] == "current":
            print("本机版本与该正式版一致。")
        if result["status"] == "ahead":
            print("本机版本领先该正式版。")
        if result["status"] == "offline" or result["stale"]:
            print("当前未取得新的发行信息。")
        if result["status"] == "unchecked":
            print("尚无检查结果。可稍后运行 biofigure update。")
        for field in ("summary", "url", "guidance"):
            if result.get(field):
                print(result[field])
    return 1 if result["status"] == "offline" else 0


if __name__ == "__main__":
    raise SystemExit(main())
