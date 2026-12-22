#!/usr/bin/env python3
"""Your Bitwarden vault for the search's Vault segment (services/Vault.qml), through rbw (its agent keeps the vault
unlocked in the background, as the browser extension does, and locks it again after rbw's lock_timeout).

  vault.py list               JSON {"state", "entries"}: state is "missing" (no rbw), "setup" (no account set),
                              "locked" or "unlocked"; entries (unlocked only) are logins as
                              {"id", "name", "user", "folder", "uri", "totp"}. Never a password
                              With them, the account: "email", "server" and "lockTimeout" (seconds)
  vault.py copy ID FIELD [S]  Copies a login's password, username or code (its 2FA code) to the clipboard, marked
                              sensitive so clipboard history leaves it out, and clears it after S seconds (30; 0 never)
                              if it's still there
  vault.py unlock             rbw's unlock: asks for the master password in the shell's password drawer
                              (pinentry.py, set as rbw's pinentry unless you chose another one)
  vault.py lock | sync        Locks the vault now, or fetches it from the server again
  vault.py lock-after S       How long the vault stays unlocked (rbw's lock_timeout)
  vault.py clear SHA256 S     (used by copy) after S seconds, clears the clipboard if it still holds that copy
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

CLEAR_AFTER = 30  # Seconds a copied secret stays on the clipboard
PINENTRY = str(Path(__file__).resolve().with_name("pinentry.py"))


def rbw(*args, stdin=None, timeout=20):
    return subprocess.run(["rbw", *args], check=False, capture_output=True, text=True, input=stdin, timeout=timeout)


def config():
    try:
        return json.loads(rbw("config", "show").stdout or "{}")
    except ValueError:
        return {}


def state(conf):
    if not shutil.which("rbw"):
        return "missing"
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "rbw"
    if not conf.get("email") or not any(cache.glob("*.json")):  # No account, or never logged in (no synced vault)
        return "setup"
    return "unlocked" if rbw("unlocked").returncode == 0 else "locked"


def raw(entry_id):
    try:
        return json.loads(rbw("get", "--raw", entry_id).stdout or "{}")
    except (ValueError, subprocess.SubprocessError):
        return {}


def entries():
    rows = [line.split("\t") for line in rbw("list", "--fields", "id,name,user,folder").stdout.splitlines() if line]
    rows = [r + [""] * (4 - len(r)) for r in rows]
    with ThreadPoolExecutor(8) as pool:  # One agent call each: in parallel, a few hundred take about a second
        details = list(pool.map(lambda r: raw(r[0]), rows))
    out = []
    for (entry_id, name, user, folder), detail in zip(rows, details, strict=True):
        data = detail.get("data") or {}
        if "password" not in data:  # Cards, identities and notes: not logins
            continue
        uris = data.get("uris") or []
        out.append({"id": entry_id, "name": name, "user": user or data.get("username") or "", "folder": folder,
                    "uri": (uris[0].get("uri") if uris and isinstance(uris[0], dict) else "") or "",
                    "totp": bool(data.get("totp"))})
    out.sort(key=lambda e: e["name"].lower())
    return out


def copy(entry_id, field, seconds):
    if field == "code":
        result = rbw("code", entry_id)
        value = result.stdout.strip()
        if result.returncode != 0 or not value:
            return {"error": "This login has no 2FA code"}
    else:
        data = raw(entry_id).get("data") or {}
        value = data.get("password" if field == "password" else "username") or ""
        if not value:
            return {"error": "Nothing to copy"}
    subprocess.run(["wl-copy", "--sensitive"], check=False, input=value, text=True, timeout=5)
    digest = hashlib.sha256(value.encode()).hexdigest()
    if seconds > 0:
        subprocess.Popen([sys.executable, "-I", __file__, "clear", digest, str(seconds)], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return {"ok": True}


def clear_later(digest, seconds):
    time.sleep(seconds)
    now = subprocess.run(["wl-paste", "-n"], check=False, capture_output=True, text=True, timeout=5).stdout
    if hashlib.sha256(now.encode()).hexdigest() == digest:  # Still ours: something copied since stays
        subprocess.run(["wl-copy", "--clear"], check=False, timeout=5)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "list":
        conf = config() if shutil.which("rbw") else {}
        st = state(conf)
        server = (conf.get("base_url") or "bitwarden.com").split("://")[-1].rstrip("/")
        print(json.dumps({"state": st, "entries": entries() if st == "unlocked" else [], "email": conf.get("email") or "",
                          "server": server, "lockTimeout": conf.get("lock_timeout") or 3600}))
    elif cmd == "copy" and len(sys.argv) in (4, 5) and sys.argv[3] in ("password", "username", "code"):
        print(json.dumps(copy(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) == 5 else CLEAR_AFTER)))
    elif cmd in ("lock", "sync"):
        sys.exit(rbw(cmd, timeout=120).returncode)
    elif cmd == "lock-after" and len(sys.argv) == 3 and sys.argv[2].isdigit():
        sys.exit(rbw("config", "set", "lock_timeout", sys.argv[2]).returncode)
    elif cmd == "unlock":
        if config().get("pinentry", "pinentry") in ("pinentry", ""):  # rbw's default (a plain window): the drawer instead
            rbw("config", "set", "pinentry", PINENTRY)
        result = rbw("unlock", timeout=300)
        # It was right (or given up on): the drawer goes now, not after its few seconds of waiting to hear
        subprocess.run(["qs", "-c", "Ninomae", "ipc", "call", "password", "done"], capture_output=True, check=False)
        if result.returncode:  # Why, for the shell to show (cancelling the window ends up here too)
            print((result.stderr.strip().splitlines() or ["rbw unlock failed"])[-1].removeprefix("rbw unlock: "))
        sys.exit(result.returncode)
    elif cmd == "clear" and len(sys.argv) == 4:
        clear_later(sys.argv[2], int(sys.argv[3]))
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
