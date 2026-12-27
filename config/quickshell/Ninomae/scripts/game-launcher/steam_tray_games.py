#!/usr/bin/env python3
"""The games Steam's tray menu can list, for their icons and what's up with them. Prints one JSON object by name:

  {"Deadlock": {"icon": "/…/f6da….jpg", "state": "waiting"}, …}
"icon" is Steam's own square one (32 px), "" when it isn't on disk. "state" is "" (ready to play), "missing" (not
installed), "installing", "updating" or "waiting" (an update to come). The menu only has names, so these are the games
played last, installed or not, and the ones added to Steam by hand.

Usage: steam_tray_games.py
"""
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Also when run with -I
from steam_appinfo import apps

STEAM = os.path.expanduser("~/.local/share/Steam")
RECENT = 25  # The menu lists five
INSTALLED, UPDATE_NEEDED = 4, 2
UPDATING = 256 | 1024 | 1048576  # Update running, started, downloading


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def field(text, key):
    found = re.search(rf'"{key}"\s+"([^"]*)"', text, re.IGNORECASE)
    return found[1] if found else ""


def last_played():
    """The appids played last, newest first, over every account on this computer"""
    played = {}
    for path in glob.glob(f"{STEAM}/userdata/*/config/localconfig.vdf"):
        for appid, body in re.findall(r'"(\d+)"\s*\{([^{}]*)', read(path)):
            when = field(body, "LastPlayed")
            if when.isdigit():
                played[int(appid)] = max(played.get(int(appid), 0), int(when))
    return sorted(played, key=lambda a: -played[a])[:RECENT]


def manifests():
    """{appid: its manifest's text} in every library"""
    folders = {STEAM, *re.findall(r'"path"\s+"([^"]+)"', read(f"{STEAM}/steamapps/libraryfolders.vdf"))}
    out = {}
    for folder in folders:
        for path in glob.glob(f"{glob.escape(folder)}/steamapps/appmanifest_*.acf"):
            text = read(path)
            if field(text, "appid").isdigit():
                out[int(field(text, "appid"))] = text
    return out


def state(manifest):
    if not manifest:
        return "missing"
    flags = int(field(manifest, "StateFlags") or 0)
    if not flags & INSTALLED:
        return "installing"
    return "updating" if flags & UPDATING else "waiting" if flags & UPDATE_NEEDED else ""


def icon(appid):
    # Named by its hash. The art beside it has names (library_600x900.jpg)
    found = [p for p in glob.glob(f"{STEAM}/appcache/librarycache/{appid}/*.jpg")
             if re.fullmatch(r"[0-9a-f]{40}\.jpg", os.path.basename(p))]
    return found[0] if found else ""


def added_by_hand():
    names = []
    for path in glob.glob(f"{STEAM}/userdata/*/config/shortcuts.vdf"):
        with open(path, "rb") as f:
            names += re.findall(rb"\x01appname\x00([^\x00]+)", f.read(), re.IGNORECASE)
    return [n.decode("utf-8", "replace") for n in names]


def main():
    here = manifests()
    names = {appid: field(text, "name") for appid, text in here.items()}
    for appid, info in apps(a for a in last_played() if a not in names).items():
        names[appid] = str((info.get("common") or {}).get("name", ""))
    games = {n: {"icon": "", "state": ""} for n in added_by_hand()}
    for appid, name in names.items():
        if name:
            games[name] = {"icon": icon(appid), "state": state(here.get(appid))}
    print(json.dumps(games))


if __name__ == "__main__":
    main()
