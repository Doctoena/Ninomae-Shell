#!/usr/bin/env python3
"""The apps that things open in: Settings → Advanced and the app shortcuts (hypr/hyprland/keybinds.lua).

  default_apps.py state          → {kind: {id, command, options: [{id, command}], get: [{package, name}]}} (JSON)
  default_apps.py set KIND ID    opens that kind of file with this app from now on (~/.config/mimeapps.list)
  default_apps.py open KIND      starts the kind's app, else the first one there is (FIRST)
  default_apps.py get KIND PKG   installs a package in this terminal, then opens the kind with it

Files, text, pictures and so on are the system's own defaults (MIME), so every app agrees with them. The rest is a
command in the shell's config (apps.terminal, apps.codeEditor, apps.taskManager…), which Settings writes.
"""
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
MIMEAPPS = CONFIG / "mimeapps.list"
DATA = [Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share"), HOME / ".local/share/flatpak/exports/share",
        Path("/var/lib/flatpak/exports/share"),
        *map(Path, (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")), Path("/usr/share")]

OFFICE = ["application/vnd.oasis.opendocument.text", "application/vnd.oasis.opendocument.spreadsheet",
          "application/vnd.oasis.opendocument.presentation", "application/msword", "application/vnd.ms-excel",
          "application/vnd.ms-powerpoint", "application/rtf",
          *(f"application/vnd.openxmlformats-officedocument.{x}" for x in
            ("wordprocessingml.document", "spreadsheetml.sheet", "presentationml.presentation"))]
# Kind → the types it covers, the first standing for all of them
MIMES = {
    "browser": ["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"],
    "files": ["inode/directory"],
    "text": ["text/plain", "text/markdown", "text/csv", "application/json", "application/xml", "application/x-shellscript",
             "application/toml", "application/yaml", "text/x-python", "text/x-lua", "text/css"],
    "office": OFFICE,
    "pictures": ["image/png", "image/jpeg", "image/webp", "image/gif", "image/avif", "image/jxl", "image/heif",
                 "image/bmp", "image/tiff", "image/svg+xml"],
    "videos": ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo", "video/mpeg"],
    "music": ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-vorbis+ogg", "audio/x-opus+ogg", "audio/mp4", "audio/x-wav", "audio/aac"],
    "pdf": ["application/pdf"],
    "archives": ["application/zip", "application/x-7z-compressed", "application/vnd.rar", "application/x-tar",
                 "application/x-compressed-tar", "application/x-xz-compressed-tar", "application/zstd"],
    "email": ["x-scheme-handler/mailto"],
}
# The app's other types of the same sort go to it as well
SORT = {"pictures": "image/", "videos": "video/", "music": "audio/"}
# Kind → its command in the shell's config
OPTIONS = {"terminal": "terminal", "code": "codeEditor", "taskManager": "taskManager", "volumeMixer": "volumeMixer",
           "network": "network", "bluetooth": "bluetooth"}
# Offered when an app's of one of these categories (kinds with types go by those too)
CATEGORIES = {"files": {"FileManager"}, "terminal": {"TerminalEmulator"}, "code": {"IDE", "TextEditor"}, "text": {"TextEditor"},
              "taskManager": {"Monitor"}, "volumeMixer": {"Mixer"}, "browser": {"WebBrowser"}}
NAMED = {"network": r"nm-connection-editor|network", "bluetooth": r"blue(man-manager|tooth|devil|berry)|overskride"}
# Nothing chosen: the first of these that's there. A command, or (programs it needs, command)
FIRST = {
    "terminal": ["kitty -1", "foot", "alacritty", "wezterm", "konsole", "kgx", "uxterm", "xterm"],
    "files": ["nautilus", "nemo", "thunar", "dolphin", ("kitty fish yazi", "kitty -1 fish -c yazi")],
    "code": ["code", "codium", "cursor", "zed", "zedit", "zeditor", "kate", "gnome-text-editor", "emacs",
             ("kitty nvim", "kitty -1 nvim"), ("kitty micro", "kitty -1 micro")],
    "text": ["kate", "gnome-text-editor", "emacs"],
    "office": ["wps", "onlyoffice-desktopeditors", "libreoffice"],
    "taskManager": [("kitty btop", "kitty -1 btop")],
    "volumeMixer": ["pavucontrol-qt", "pavucontrol"],
    "network": ["nm-connection-editor"],
    "bluetooth": ["blueman-manager", ("kitty bluetoothctl", "kitty -1 bluetoothctl")],
}
# How a terminal is told what to run. Others: "-e"
RUNS = {"kitty": "kitty -1", "foot": "foot", "wezterm": "wezterm start --", "gnome-terminal": "gnome-terminal --", "kgx": "kgx --",
        "ptyxis": "ptyxis --", "xfce4-terminal": "xfce4-terminal -x"}
# To install (Fedora's packages): package, name, and how its desktop file starts
GET = {
    "text": [("gnome-text-editor", "Text Editor", "org.gnome.TextEditor"), ("kate", "Kate", "org.kde.kate")],
    "office": [("libreoffice", "LibreOffice", "libreoffice")],
    "pictures": [("loupe", "Image Viewer", "org.gnome.Loupe")],
    "pdf": [("papers", "Document Viewer", "org.gnome.Papers")],
    "email": [("thunderbird", "Thunderbird", ("net.thunderbird", "thunderbird", "org.mozilla.thunderbird"))],
    "archives": [("file-roller", "File Roller", "org.gnome.FileRoller")],
    "videos": [("celluloid", "Celluloid", "io.github.celluloid")],
    "taskManager": [("mission-center", "Mission Center", "io.missioncenter")],
    "volumeMixer": [("pavucontrol", "Volume Control", "org.pulseaudio.pavucontrol")],
    "network": [("nm-connection-editor", "Connection Editor", "nm-connection-editor")],
    "bluetooth": [("blueman", "Bluetooth Manager", "blueman-manager")],
}


def desktop_apps():
    """{id: {path, exec, terminal, categories, mimes, hidden, cwd}}, the first of each id as the system picks it"""
    out = {}
    for folder in dict.fromkeys(d / "applications" for d in DATA):
        for path in sorted(folder.rglob("*.desktop")) if folder.is_dir() else []:
            app = str(path.relative_to(folder))[:-8].replace("/", "-")
            if app in out:
                continue
            entry, section = {}, ""
            try:
                for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
                    if line.startswith("["):
                        section = line.strip()
                    elif section == "[Desktop Entry]" and "=" in line:
                        key, _, value = line.partition("=")
                        entry.setdefault(key.strip(), value.strip())
            except OSError:
                continue
            tryexec = entry.get("TryExec")
            out[app] = {"exec": words(entry.get("Exec", "")), "terminal": entry.get("Terminal") == "true", "cwd": entry.get("Path", ""),
                        "categories": set(entry.get("Categories", "").split(";")), "mimes": set(filter(None, entry.get("MimeType", "").split(";"))),
                        "hidden": entry.get("NoDisplay") == "true" or entry.get("Hidden") == "true" or bool(tryexec and not shutil.which(tryexec))}
    return out


def words(command):
    """An Exec line as arguments, without the places for files (%U…)"""
    try:
        parts = shlex.split(command)
    except ValueError:
        return []
    return [p.replace("%%", "%") for p in parts if not re.fullmatch(r"%[a-zA-Z]", p)]


def shell_config():
    try:
        return json.loads((CONFIG / "ninomae-shell/config.json").read_text())["apps"]
    except (OSError, ValueError, KeyError):
        return {}


def terminal_words(conf):
    return shlex.split(conf.get("terminal") or "kitty -1")


def command_of(entry, conf):
    parts = (terminal_words(conf) if entry["terminal"] else []) + entry["exec"]
    return (f"cd {shlex.quote(entry['cwd'])} && " if entry["cwd"] else "") + shlex.join(parts)


def run_prefix(program):
    name = os.path.basename(program)
    return RUNS.get(name, f"{program} -e")


def first(kind):
    for item in FIRST.get(kind, []):
        needs, command = item if isinstance(item, tuple) else (item.split()[0], item)
        if all(shutil.which(n) for n in needs.split()):
            return command
    return ""


def chosen_command(kind, conf):
    """The command in the shell's config, if what it starts is there. A shipped "launch_first_available.sh" is no choice"""
    command = conf.get(OPTIONS[kind], "")
    if not command or "launch_first_available.sh" in command:
        return ""
    try:
        program = shlex.split(command)[0]
    except (ValueError, IndexError):
        return ""
    if program == "cd" or shutil.which(os.path.expanduser(program)):
        return command
    return ""


def owner_of(command, apps):
    """The app a command starts: "kitty -1 btop" → btop"""
    for app, entry in apps.items():
        if entry["exec"] and not entry["hidden"] and command.endswith(shlex.join(entry["exec"])) and len(entry["exec"]) > 1:
            return app
    try:
        parts = [p for p in shlex.split(command.split(" && ")[-1]) if not p.startswith("-") and p != "start"]
    except ValueError:
        return ""
    if not parts:
        return ""
    program = os.path.basename(parts[1] if len(parts) > 1 and any("TerminalEmulator" in e["categories"] and e["exec"][:1]
        and os.path.basename(e["exec"][0]) == os.path.basename(parts[0]) for e in apps.values()) else parts[0])
    fits = [a for a, e in apps.items() if e["exec"] and os.path.basename(shutil.which(e["exec"][0]) or e["exec"][0]) == program]
    real = shutil.which(program) # /usr/bin/code is a link to /usr/share/code/bin/code, beside what the app starts
    if not fits and real:
        folder = os.path.dirname(os.path.realpath(real))
        fits = [a for a, e in apps.items() if e["exec"] and os.path.basename(e["exec"][0]) == program and folder.startswith(os.path.dirname(e["exec"][0]))]
    fits.sort(key=lambda a: (apps[a]["hidden"], len(apps[a]["exec"])))
    return fits[0] if fits else ""


def read_defaults():
    """What [Default Applications] says in your own mimeapps.list: {type: [ids]}"""
    out, section = {}, ""
    try:
        for line in MIMEAPPS.read_text(encoding="utf-8").splitlines():
            if line.startswith("["):
                section = line.strip()
            elif section == "[Default Applications]" and "=" in line:
                key, _, value = line.partition("=")
                out[key.strip()] = [v.strip().removesuffix(".desktop") for v in value.split(";") if v.strip()]
    except OSError:
        pass
    return out


def write_defaults(new):
    lines = MIMEAPPS.read_text(encoding="utf-8").splitlines() if MIMEAPPS.exists() else []
    out, section, seen = [], "", False
    for line in lines:
        if line.startswith("["):
            section = line.strip()
        if section == "[Default Applications]" and "=" in line and line.partition("=")[0].strip() in new:
            continue
        out.append(line)
        if line.strip() == "[Default Applications]" and not seen:
            seen = True
            out += [f"{key}={value}.desktop" for key, value in new.items()]
    if not seen:
        out += [*([""] if out and out[-1] else []), "[Default Applications]", *(f"{key}={value}.desktop" for key, value in new.items())]
    MIMEAPPS.parent.mkdir(parents=True, exist_ok=True)
    target = Path(os.path.realpath(MIMEAPPS)) # A link stays one
    part = target.with_name(target.name + ".part")
    part.write_text("\n".join(out) + "\n", encoding="utf-8")
    part.replace(target)


def system_default(mime):
    try:
        out = subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return out.strip().split(";")[0].removesuffix(".desktop")


def state():
    apps, conf = desktop_apps(), shell_config()
    with ThreadPoolExecutor() as pool:
        defaults = dict(zip(MIMES, pool.map(lambda kind: system_default(MIMES[kind][0]), MIMES), strict=True))
    dnf = shutil.which("dnf") is not None
    out = {}
    for kind in [*MIMES, *OPTIONS]:
        command = ""
        app = defaults.get(kind, "")
        if app not in apps or apps[app]["hidden"]: # A helper (kitty's URL launcher takes folders) is nobody's choice
            app = ""
        if not app:
            command = (chosen_command(kind, conf) if kind in OPTIONS else "") or first(kind)
            app = owner_of(command, apps) if command else ""
        fits = []
        for other, entry in apps.items():
            if entry["hidden"] or not entry["exec"]:
                continue
            if (entry["categories"] & CATEGORIES.get(kind, set())
                    or (kind in MIMES and kind != "files" and MIMES[kind][0] in entry["mimes"])
                    or (kind in NAMED and re.search(NAMED[kind], other, re.I))):
                fits.append(other)
        if app and app not in fits:
            fits.append(app)
        options = [{"id": other, "command": run_prefix(apps[other]["exec"][0]) if kind == "terminal" else command_of(apps[other], conf)}
                   for other in fits]
        usual = first(kind) if kind in OPTIONS else "" # One with no menu entry of its own (nm-connection-editor)
        for plain in dict.fromkeys(c for c in (command, usual) if c):
            if not owner_of(plain, apps):
                options.append({"id": "", "command": plain})
        get = [{"package": package, "name": name} for package, name, starts in GET.get(kind, [])
               if dnf and not shutil.which(package) and not any(a.startswith(starts) for a in apps)]
        out[kind] = {"id": app, "command": command, "options": options, "get": get}
    print(json.dumps(out))


def choose(kind, app):
    apps = desktop_apps()
    if kind not in MIMES or app not in apps:
        sys.exit(f"No such kind or app: {kind} {app}")
    its = apps[app]["mimes"]
    types = [m for m in MIMES[kind] if m in its] or MIMES[kind]
    if MIMES[kind][0] not in types:
        types.insert(0, MIMES[kind][0])
    if kind in SORT:
        types += sorted(m for m in its if m.startswith(SORT[kind]) and m not in types)
    write_defaults(dict.fromkeys(types, app))


def open_kind(kind):
    conf = shell_config()
    command = ""
    if kind == "terminal":
        # What it's started with to run something, without the "run this" at its end
        command = re.sub(r"(\s+start)?\s+(--|-e|-x)$", "", chosen_command(kind, conf)) or os.environ.get("TERMINAL", "")
        if not command or not shutil.which(command.split()[0]):
            command = first(kind)
    elif kind in OPTIONS:
        command = chosen_command(kind, conf) or first(kind)
    elif kind in MIMES:
        apps = desktop_apps()
        app = next((a for a in read_defaults().get(MIMES[kind][0], []) if a in apps and apps[a]["exec"]), None)
        command = command_of(apps[app], conf) if app else first(kind)
    if not command:
        subprocess.run(["notify-send", "-a", "Ninomae", "No app to open", "Choose one in Settings → Advanced"], check=False)
        sys.exit(1)
    os.execvp("bash", ["bash", "-c", command if " && " in command else f"exec {command}"])


def get(kind, package):
    if not any(package == p for p, _, _ in GET.get(kind, [])):
        sys.exit(f"Not one of the offered packages: {package}")
    if subprocess.run(["sudo", "dnf", "install", package]).returncode != 0:
        input("\nNot installed. Enter closes this.")
        sys.exit(1)
    files = subprocess.run(["rpm", "-ql", package], capture_output=True, text=True).stdout.splitlines()
    ids = [os.path.basename(f)[:-8] for f in files if f.endswith(".desktop") and "/applications/" in f]
    apps = desktop_apps()
    starts = next(s for p, _, s in GET[kind] if p == package)
    ids = [i for i in ids if i in apps] or [a for a in apps if a.startswith(starts)] # LibreOffice's own package is empty
    if kind in MIMES and ids:
        fits = [i for i in ids if MIMES[kind][0] in apps[i]["mimes"]]
        choose(kind, (fits or ids)[0])


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["state"]:
            state()
        case ["set", kind, app]:
            choose(kind, app)
        case ["open", kind]:
            open_kind(kind)
        case ["get", kind, package]:
            get(kind, package)
        case _:
            sys.exit(__doc__)
