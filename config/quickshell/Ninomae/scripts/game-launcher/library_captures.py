#!/usr/bin/env python3
"""The whole library's captures, for the launcher's stats page: the screenshots the shell saved
(<Pictures>/Screenshots/Games/<game>/, as find_screenshots.py names them) and the gameplay clips
(<clips folder>/<game>/).

Usage: library_captures.py <clips folder> <clip thumbnail cache>
Prints one JSON object:
  {"shots", "clips", "shotsDir", "clipsDir", "latest": [{"kind": "shot"|"clip", "time", "image", "duration" (a clip's
   seconds, 0 when not known yet), "game": its folder's name, the game's name made safe (GameClips.safeName)}]}
latest: the newest few of both, each with a picture to show ("image": the shot, or the frame the Clips page made
for a clip, made here when it hasn't been yet; "" if that fails).
"""
import heapq, json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I leaves the script's own folder out
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "clips"))
from find_screenshots import EXTENSIONS as SHOTS, games_dir
from list_clips import details  # noqa: E402 (a clip's length and thumbnail: list_clips.py's, made once, cached)
VIDEO = (".mp4", ".mkv", ".webm", ".mov")
LATEST = 10  # The stats page's Captures section: as many of the newest as fit across it




def per_game(root, extensions, kind, out, found):
    """The files in each game's folder under root: counted into out[kind + "s"] and listed in found as (time, kind,
    path, the folder's name, stat)"""
    try:
        games = [g for g in os.scandir(root) if g.is_dir()] if root else []
    except OSError:
        return
    for game in games:
        try:
            entries = list(os.scandir(game.path))
        except OSError:
            continue
        for e in entries:
            if e.name.lower().endswith(extensions) and e.is_file():
                st = e.stat()
                out[kind + "s"] += 1
                found.append((st.st_mtime, kind, e.path, game.name, st))


def main():
    clips_root, cache = (sys.argv[1:3] + ["", ""])[:2]
    out = {"shots": 0, "clips": 0, "shotsDir": games_dir(), "clipsDir": clips_root}
    found = []
    per_game(games_dir(), SHOTS, "shot", out, found)
    per_game(clips_root, VIDEO, "clip", out, found)
    if cache:
        os.makedirs(cache, exist_ok=True)
    latest = []
    for time, kind, path, game, st in heapq.nlargest(LATEST, found, key=lambda f: f[0]):
        meta, image = details(path, st, cache) if kind == "clip" and cache else ({"duration": 0}, path if kind == "shot" else "")
        latest.append({"kind": kind, "time": time, "image": image, "duration": meta["duration"], "game": game})
    out["latest"] = latest
    print(json.dumps(out))


if __name__ == "__main__":
    main()
