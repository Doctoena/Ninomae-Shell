#!/usr/bin/env python3
"""A Steam friend's avatar, for notifications that name them without a picture.

steam_friend_avatar.py "<name>" ["<game>"] prints the path of the friend's avatar (cached in
~/.cache/quickshell/steam-avatars), or nothing when no friend has that name. Names and avatar
hashes come from Steam's localconfig.vdf (its friends list); the picture is the public one on
Steam's avatar CDN, fetched once per avatar. A nickname you gave them isn't in that list: with a
game ("is playing Deadlock"), that game's box art from the launcher's cache instead.
"""
import glob
import json
import os
import re
import sys
import urllib.request

STEAM_DIRS = ["~/.local/share/Steam", "~/.steam/steam", "~/.var/app/com.valvesoftware.Steam/data/Steam"]
CACHE = os.path.expanduser("~/.cache/quickshell/steam-avatars")
GAMES = os.path.expanduser("~/.cache/quickshell/game-launcher/games_cache.json")
TOKEN = re.compile(r'"((?:[^"\\]|\\.)*)"|([{}])')


def parse_vdf(text):
    """Text VDF as nested dicts (later keys win)."""
    root, stack, key = {}, [], None
    node = root
    for m in TOKEN.finditer(text):
        if m.group(2) == "{":
            child = {}
            node[key] = child
            stack.append(node)
            node, key = child, None
        elif m.group(2) == "}":
            node = stack.pop() if stack else root
            key = None
        elif key is None:
            key = m.group(1)
        else:
            node[key] = m.group(1)
            key = None
    return root


def avatar_hash(name):
    for base in STEAM_DIRS:
        for path in glob.glob(os.path.expanduser(base) + "/userdata/*/config/localconfig.vdf"):
            try:
                with open(path, encoding="utf-8", errors="replace") as f:
                    store = parse_vdf(f.read()).get("UserLocalConfigStore", {})
            except OSError:
                continue
            for friend in store.get("friends", {}).values():
                if isinstance(friend, dict) and friend.get("name") == name:
                    found = friend.get("avatar", "")
                    if re.fullmatch(r"[0-9a-f]{40}", found) and found != "0" * 40:
                        return found
    return ""


def box_art(name):
    """The game's box art from the launcher's cache (it crops well into a round picture), or an empty string"""
    try:
        with open(GAMES, encoding="utf-8") as f:
            games = json.load(f)
    except (OSError, ValueError):
        return ""
    for game in games if isinstance(games, list) else []:
        if isinstance(game, dict) and str(game.get("name", "")).casefold() == name.casefold():
            art = game.get("boxArt") or ""  # Its "icon" is the wide title logo
            return art if os.path.isfile(art) else ""
    return ""


def main():
    if len(sys.argv) not in (2, 3) or not sys.argv[1]:
        return
    found = avatar_hash(sys.argv[1])
    if not found:
        art = box_art(sys.argv[2]) if len(sys.argv) == 3 and sys.argv[2] else ""
        if art:
            print(art)
        return
    target = os.path.join(CACHE, found + ".jpg")
    if not os.path.exists(target):
        os.makedirs(CACHE, exist_ok=True)
        url = f"https://avatars.steamstatic.com/{found}_full.jpg"
        try:
            with urllib.request.urlopen(url, timeout=6) as response:
                data = response.read()
        except OSError:
            return
        if not data:
            return
        partial = target + ".part"
        with open(partial, "wb") as f:
            f.write(data)
        os.replace(partial, target)
    print(target)


if __name__ == "__main__":
    main()
