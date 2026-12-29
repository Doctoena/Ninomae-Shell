#!/usr/bin/env python3
"""The apps that start when you log in (Settings → Startup, services/StartupApps.qml).

startup.py run         starts them, a moment apart. Once per Hyprland session: a shell restart starts nothing
startup.py start ID    starts one now
startup.py status      what the page shows, as JSON: which run, how each start went, the ones apps asked for themselves
startup.py watch ID    (run and start use it, through Hyprland) starts the app and notes whether it stayed up

The list is ~/.config/ninomae-shell/startup.json:
  {"apps": [{"id": "vesktop", "on": true, "how": "window" | "tray" | "workspace", "workspace": 2}], "forgotten": [ids]}
Steam's `on` is the shell's own option (gameLauncher.steamAtLogin), which Settings → Games has too. Hyprland doesn't
read ~/.config/autostart, where apps put themselves: those are offered on the page, off until you turn them on.
"""
import fcntl
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "quickshell/user"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}")
SESSION = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
LIST = CONFIG / "ninomae-shell/startup.json"
SHELL_CONFIG = CONFIG / "ninomae-shell/config.json"
RESULTS = STATE / "startup_results.json"
GAP = 2 # Seconds between two apps
SETTLE = 12 # An app still there after this long came up
TRAY = { # What each app takes to start without its window
    "steam": "-silent",
    "vesktop": "--start-minimized",
    "dev.vencord.Vesktop": "--start-minimized",
    "discord": "--start-minimized",
    "com.discordapp.Discord": "--start-minimized",
    "org.telegram.desktop": "-startintray",
    "signal-desktop": "--start-in-tray",
    "org.signal.Signal": "--start-in-tray",
    "org.keepassxc.KeePassXC": "--minimized",
    "protonmail-bridge": "--no-window",
}
# The same, in the command an app put in ~/.config/autostart
QUIET = re.compile(r"(^|\s)\"?--?(no-window|silent|hidden|hide|minimi[sz]ed|start-minimi[sz]ed|start-?in-?tray|tray|background)\"?(\s|$)")
SHARED_DIRS = {"/usr/bin", "/bin", "/usr/local/bin", "/usr/sbin", str(HOME / ".local/bin")}


def read(path, default):
    try:
        value = json.loads(path.read_text())
    except (OSError, ValueError):
        return default
    return value if isinstance(value, type(default)) else default


def desktop(path):
    """The [Desktop Entry] of a file, or None"""
    try:
        text = path.read_text(errors="replace")
    except OSError:
        return None
    entry = None
    for line in map(str.strip, text.splitlines()):
        if line.startswith("["):
            if entry is not None: # The next part: its actions
                break
            if line == "[Desktop Entry]":
                entry = {}
        elif entry is not None and "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)
            entry[key.rstrip()] = value.lstrip()
    return entry


def app_folders():
    system = (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    extra = [str(DATA / "flatpak/exports/share"), "/var/lib/flatpak/exports/share"]
    return [Path(d) / "applications" for d in dict.fromkeys([str(DATA), *system, *extra]) if d]


def app(app_id):
    for folder in app_folders():
        path = folder / f"{app_id}.desktop"
        if path.is_file():
            return desktop(path)
    return None


def asked():
    """What apps put in ~/.config/autostart: {app id: its entry}"""
    found, names = {}, None
    for path in sorted((CONFIG / "autostart").glob("*.desktop")):
        entry = desktop(path)
        if not entry or not entry.get("Exec") or entry.get("Hidden", "").lower() == "true" \
                or entry.get("X-GNOME-Autostart-enabled", "").lower() == "false" \
                or (entry.get("OnlyShowIn") and "Hyprland" not in entry["OnlyShowIn"].split(";")):
            continue
        app_id = path.stem
        if app(app_id) is None: # Named differently from the app itself: by its name
            if names is None:
                names = {}
                for folder in reversed(app_folders()):
                    for other in folder.glob("*.desktop"):
                        names[(desktop(other) or {}).get("Name", "").lower()] = other.stem
            app_id = names.get(entry.get("Name", "").lower())
        if app_id:
            found[app_id] = entry
    return found


def words(command):
    """An Exec line as a command, without the places files would go"""
    try:
        parts = shlex.split(command)
    except ValueError:
        return []
    return [p.replace("%%", "%") for p in parts if not re.fullmatch(r"%[a-zA-Z]|@@u?", p)]


def tray_command(app_id, entry, own):
    """What starts it in the tray, or None when it can't (as far as we know)"""
    if own and QUIET.search(own.get("Exec", "")):
        return words(own["Exec"])
    if app_id in TRAY and entry:
        return [*words(entry.get("Exec", "")), TRAY[app_id]]
    return None


def wanted():
    """The list, Steam's switch as the shell has it"""
    apps = [a for a in read(LIST, {}).get("apps", []) if isinstance(a, dict) and a.get("id")]
    steam = bool(read(SHELL_CONFIG, {}).get("gameLauncher", {}).get("steamAtLogin", False))
    if steam and not any(a["id"] == "steam" for a in apps):
        apps.append({"id": "steam", "how": "tray"})
    return [{**a, "on": steam if a["id"] == "steam" else bool(a.get("on"))} for a in apps]


def processes():
    """Each of your processes: (its program's path, the script it runs, its control group)"""
    out = []
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit():
            continue
        try:
            exe = os.readlink(proc / "exe").removesuffix(" (deleted)")
            args = (proc / "cmdline").read_bytes().split(b"\0")
            out.append((exe, args[1].decode(errors="replace") if len(args) > 1 else "", (proc / "cgroup").read_text()))
        except OSError: # Gone, or not yours
            continue
    return out


def running(app_id, commands, procs):
    for command in filter(None, commands):
        if os.path.basename(command[0]) == "flatpak":
            # In the control group's name "-" is written \x2d
            if any(f"app-flatpak-{app_id}-" in group.replace("\\x2d", "-") for _, _, group in procs):
                return True
            continue
        found = shutil.which(command[0])
        if not found:
            continue
        program = os.path.realpath(found)
        folder, name = os.path.split(program)
        for exe, script, _ in procs:
            if exe == program or (script and script in (found, program)):
                return True
            if folder not in SHARED_DIRS and os.path.dirname(exe) == folder: # Its own folder: /opt/Bitwarden/bitwarden-app
                return True
            if app_id == "steam" and os.path.basename(exe) == "steam": # /usr/bin/steam is a script. The program is in your home
                return True
    return False


def commands(app_id, own):
    entry = app(app_id)
    return [words((entry or {}).get("Exec", "")), words((own or {}).get("Exec", ""))]


def note(app_id, state):
    """How a start went, for the page. Several apps' watchers write it, so one at a time"""
    STATE.mkdir(parents=True, exist_ok=True)
    with open(RUNTIME / "ninomae-startup.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        results = read(RESULTS, {})
        if results.get("session") != SESSION:
            results = {"session": SESSION, "apps": {}}
        results["apps"][app_id] = state
        temp = RESULTS.with_suffix(".new")
        temp.write_text(json.dumps(results))
        temp.replace(RESULTS)


def start(item):
    """Through Hyprland: it knows which workspace the app's window belongs on, and it has the session's environment"""
    command = shlex.join(["python3", "-I", str(Path(__file__).resolve()), "watch", item["id"], item.get("how", "window")])
    rule = ""
    if item.get("how") == "workspace":
        rule = f', {{ workspace = "{int(item.get("workspace") or 1)} silent" }}'
    try:
        subprocess.run(["hyprctl", "dispatch", f"hl.dsp.exec_cmd({json.dumps(command)}{rule})"], timeout=10,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        note(item["id"], "closed")


def watch(app_id, how):
    own = asked().get(app_id)
    entry = app(app_id)
    command = (tray_command(app_id, entry, own) if how == "tray" else None) or words((entry or {}).get("Exec", ""))
    if not command:
        return note(app_id, "missing")
    if entry and entry.get("Terminal", "").lower() == "true":
        command = [*words(read(SHELL_CONFIG, {}).get("apps", {}).get("terminal") or "kitty -e"), *command]
    folder = (entry or {}).get("Path") or str(HOME)
    try:
        process = subprocess.Popen(command, cwd=folder if os.path.isdir(folder) else str(HOME), start_new_session=True,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        return note(app_id, "missing")
    note(app_id, "starting")
    end = time.monotonic() + SETTLE
    while time.monotonic() < end and process.poll() is None:
        time.sleep(0.5)
    if process.poll() is not None: # Many hand over to another process and end: is that one there?
        time.sleep(2)
        if not running(app_id, commands(app_id, own), processes()):
            return note(app_id, "closed")
    return note(app_id, "up")


def run():
    marker = RUNTIME / f"ninomae-startup-{SESSION}"
    try:
        marker.touch(exist_ok=False)
    except FileExistsError:
        return
    before = RUNTIME / "ninomae-steam-started" # From before this list: the shell was updated while you were logged in
    if before.exists():
        return before.unlink()
    own = asked()
    for item in sorted((a for a in wanted() if a["on"]), key=lambda a: a.get("how") != "tray"): # The quiet ones first
        if running(item["id"], commands(item["id"], own.get(item["id"])), processes()):
            continue
        start(item)
        time.sleep(GAP)


def status():
    # Under a session that starts that folder itself (uwsm) those come up anyway: nothing to offer
    handled = subprocess.run(["systemctl", "--user", "-q", "is-active", "xdg-desktop-autostart.target"]).returncode == 0
    own = {} if handled else asked()
    results = read(RESULTS, {})
    went = results.get("apps", {}) if results.get("session") == SESSION else {}
    procs = processes()
    apps = {}
    for app_id in dict.fromkeys([*(a["id"] for a in wanted()), *own]):
        entry = app(app_id)
        apps[app_id] = {"installed": entry is not None, "tray": tray_command(app_id, entry, own.get(app_id)) is not None,
            "running": running(app_id, commands(app_id, own.get(app_id)), procs), "went": went.get(app_id, "")}
    print(json.dumps({"apps": apps, "asked": list(own), "trayApps": list(TRAY)}))


def main():
    match sys.argv[1:]:
        case ["run"]:
            run()
        case ["start", app_id]:
            start(next((a for a in wanted() if a["id"] == app_id), {"id": app_id}))
        case ["watch", app_id, how]:
            watch(app_id, how)
        case ["status"]:
            status()
        case _:
            sys.exit(__doc__)


main()
