#!/usr/bin/env python3
"""Your settings in one file (Settings → Advanced): everything of yours the shell keeps, none of its own files.

  backup.py save             → {"path", "time"} of the new copy, in Documents (JSON)
  backup.py last             → the same for the last one saved, {} without one
  backup.py restore FILE     puts one back, after saving what's there now, then restarts the shell and Settings
  backup.py restore-files FILE    only puts the files back

API keys and Immich's address aren't in it: they're in the system keyring. Only you can read it all the same: an old
config.json can still have a key, and shortcuts and the weather's city are yours.
"""
import io
import json
import os
import re
import socket
import subprocess
import sys
import tarfile
import time
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "quickshell/user"
LAST = STATE / "settings_backup.json"
FILES = { # Name in the copy → where it lives
    "config.json": CONFIG / "ninomae-shell/config.json",
    "keybinds.json": CONFIG / "ninomae-shell/keybinds.json",
    "window-rules.json": CONFIG / "ninomae-shell/window-rules.json",
    "startup.json": CONFIG / "ninomae-shell/startup.json",
    "displays.json": CONFIG / "ninomae-shell/displays.json", # Only goes back on the same PC
    "keyboard.lua": CONFIG / "hypr/hyprland/keyboard.lua",
    "hypridle.conf": CONFIG / "hypr/hypridle.conf",
    "weather_city.txt": STATE / "weather_city.txt",
    "mimeapps.list": CONFIG / "mimeapps.list", # Only its defaults go back, among what's there
}
ABOUT = "ninomae-backup.json"


def documents():
    try:
        out = subprocess.run(["xdg-user-dir", "DOCUMENTS"], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        out = ""
    folder = Path(out) if out and Path(out) != HOME else HOME / "Documents" # Not set: it answers with your home folder
    folder.mkdir(parents=True, exist_ok=True)
    return folder


def save(note=""):
    base = documents() / f"Ninomae settings {time.strftime('%Y-%m-%d')}{note}"
    path, n = Path(f"{base}.tar.gz"), 1
    while path.exists():
        n += 1
        path = Path(f"{base} ({n}).tar.gz")
    about = json.dumps({"ninomae": 1, "host": socket.gethostname(), "time": int(time.time())}).encode()
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as raw, tarfile.open(fileobj=raw, mode="w:gz") as tar:
        info = tarfile.TarInfo(ABOUT)
        info.size = len(about)
        tar.addfile(info, io.BytesIO(about))
        for name, source in FILES.items():
            if source.is_file():
                data = source.read_bytes()
                info = tarfile.TarInfo(name)
                info.size, info.mtime = len(data), int(source.stat().st_mtime)
                tar.addfile(info, io.BytesIO(data))
    return path


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as f: # In place: the shell watches these, and some are links
        f.write(data)


def merged_defaults(now, theirs):
    """The [Default Applications] of `theirs` put over those of `now`"""
    new, section = {}, ""
    for line in theirs.splitlines():
        if line.startswith("["):
            section = line.strip()
        elif section == "[Default Applications]" and "=" in line:
            key, _, value = line.partition("=")
            new[key.strip()] = value.strip()
    out, section, seen = [], "", False
    for line in now.splitlines():
        if line.startswith("["):
            section = line.strip()
        if section == "[Default Applications]" and "=" in line and line.partition("=")[0].strip() in new:
            continue
        out.append(line)
        if line.strip() == "[Default Applications]" and not seen:
            seen = True
            out += [f"{k}={v}" for k, v in new.items()]
    if not seen:
        out += ["[Default Applications]", *(f"{k}={v}" for k, v in new.items())]
    return "\n".join(out) + "\n"


def read(path):
    """The files in a copy, checked before anything's written"""
    found = {}
    try:
        with tarfile.open(path, "r:gz") as tar:
            for member in tar:
                if member.isfile() and member.size < 5_000_000 and member.name in (*FILES, ABOUT):
                    found[member.name] = tar.extractfile(member).read()
        about = json.loads(found.pop(ABOUT))
        for name, data in found.items():
            if name.endswith(".json"):
                json.loads(data)
        # Run as Lua by Hyprland: only as the shell writes it
        if "keyboard.lua" in found:
            code = "\n".join(line.split("--")[0] for line in found["keyboard.lua"].decode().splitlines())
            if not re.fullmatch(r'\s*return\s*\{\s*(\w+\s*=\s*"[\w-]*"\s*,?\s*)*\}\s*', code):
                raise ValueError("keyboard.lua")
    except (OSError, tarfile.TarError, ValueError, KeyError, EOFError) as e:
        sys.exit(f"That isn't a copy of Ninomae's settings ({e})")
    return about, found


def restore_files(path):
    about, found = read(path)
    save(" before going back")
    if about.get("host") != socket.gethostname():
        found.pop("displays.json", None)
    for name, data in found.items():
        target = FILES[name]
        if name == "mimeapps.list":
            data = merged_defaults(target.read_text() if target.is_file() else "", data.decode()).encode()
        write(target, data)
    # What the copy didn't have wasn't set then
    for name in ("keybinds.json",):
        if name not in found and FILES[name].is_file():
            FILES[name].unlink()


def restore(path):
    restore_files(path)
    here = Path(__file__).resolve().parents[1]
    subprocess.run(["hyprctl", "reload"], capture_output=True, check=False)
    subprocess.Popen([here / "idle/start.sh", "--restart"], start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # Through Hyprland, so the restart outlives the Settings window that asked for it
    script = "~/.config/hypr/hyprland/scripts/restart_shell.sh; sleep 2; ~/.config/quickshell/Ninomae/scripts/open-settings.sh advanced"
    subprocess.run(["hyprctl", "dispatch", f'hl.dsp.exec_cmd("{script}")'], capture_output=True, check=False)


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["save"]:
            path = save()
            entry = {"path": str(path), "time": int(time.time())}
            write(LAST, json.dumps(entry).encode())
            print(json.dumps(entry))
        case ["last"]:
            try:
                entry = json.loads(LAST.read_text())
                print(json.dumps(entry if Path(entry["path"]).is_file() else {}))
            except (OSError, ValueError, KeyError):
                print("{}")
        case ["restore", path]:
            restore(path)
        case ["restore-files", path]:
            restore_files(path)
        case _:
            sys.exit(__doc__)
