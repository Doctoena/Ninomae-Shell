#!/usr/bin/env python3
"""The News sheet's pictures, made small once and kept on disk. Posts link their art at full size (PNGs of 1-3 MB,
up to 4K) and the sheet showed each straight from the web: every opening fetched them all again, and the shell
decoded every one at full size, even for a 28 px circle. This fetches each once and keeps two WebP copies (the
transparency kept): "thumb", 96 px on its short side, for the post list, and "large", at most 1600 px wide, for
the banner and the article. Copies unused for 30 days are cleared. Runs with the shell's Python
(~/.local/state/quickshell/.venv, which has Pillow).

Usage: news_art.py <cache dir> <url>...
Prints JSON: {url: {"thumb": path, "large": path}}, or {url: {"failed": true}} for one it couldn't fetch or read
(the sheet shows that one from the web as before).
"""
import hashlib
import io
import json
import os
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

try:
    from PIL import Image
except ImportError:
    Image = None

THUMB_SIDE = 96
LARGE_WIDTH = 1600
KEEP_DAYS = 30


def paths(folder, url):
    key = hashlib.sha1(url.encode()).hexdigest()
    return {"thumb": os.path.join(folder, key + "_thumb.webp"), "large": os.path.join(folder, key + "_large.webp")}


def make(folder, url):
    out = paths(folder, url)
    if all(os.path.isfile(p) for p in out.values()):
        now = time.time()
        for p in out.values():
            os.utime(p, (now, now))  # Still in use: kept past the clear-out
        return out
    if Image is None or not url.startswith("https://"):
        return {"failed": True}
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(request, timeout=15) as response:
            data = response.read(40 * 1024 * 1024)
        with Image.open(io.BytesIO(data)) as im:
            im.load()
            im = im.convert("RGBA" if "A" in im.getbands() or "transparency" in im.info else "RGB")
            large = im.copy()
            if large.width > LARGE_WIDTH:
                large = large.resize((LARGE_WIDTH, max(1, round(im.height * LARGE_WIDTH / im.width))), Image.LANCZOS)
            scale = THUMB_SIDE / min(im.width, im.height)
            thumb = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.LANCZOS) \
                if scale < 1 else im
            for picture, key in ((thumb, "thumb"), (large, "large")):
                picture.save(out[key] + ".tmp", "WEBP", quality=88, method=4)
                os.replace(out[key] + ".tmp", out[key])
        return out
    # Any picture that can't be fetched or read (network errors and unreadable files are OSErrors) is shown from the web
    except (OSError, ValueError, Image.DecompressionBombError):
        return {"failed": True}


def clear_old(folder):
    cutoff = time.time() - KEEP_DAYS * 86400
    for entry in os.scandir(folder):
        try:
            if entry.stat().st_mtime < cutoff:
                os.remove(entry.path)
        except OSError:
            pass


def main():
    cache_dir, urls = sys.argv[1], list(dict.fromkeys(u for u in sys.argv[2:] if u))
    folder = os.path.join(cache_dir, "news", "art")
    os.makedirs(folder, exist_ok=True)
    with ThreadPoolExecutor(max_workers=6) as pool:
        results = dict(zip(urls, pool.map(lambda u: make(folder, u), urls), strict=True))
    print(json.dumps(results))
    clear_old(folder)


if __name__ == "__main__":
    main()
