#!/usr/bin/env python3
"""A local relay for a YouTube video's streams, for the News sheet's player (YouTubePlayer.qml).

YouTube sends a stream fetched as one long download at about real time or slower (~120 KB/s, under a
1080p stream's ~300 KB/s), so the player starved: it stuttered, and froze for seconds after a jump.
Fetched in pieces (10 MB ranges, as mpv and yt-dlp do) the same stream comes at full speed. Qt's
player can't do that itself, so it reads from here: each request (with the Range it asks for, to
jump) is answered from YouTube in 10 MB pieces.

Usage: yt_relay.py <stream url> [<stream url>]
Prints "PORT <n>" once it listens (127.0.0.1 only); stream k is then http://127.0.0.1:<n>/<k>.
Runs until it's stopped, or its parent (the shell) is gone.
"""
import os
import re
import sys
import threading
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PIECE = 10 * 1024 * 1024
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Safari/537.36"
URLS = sys.argv[1:]
SIZES = {}
SIZES_LOCK = threading.Lock()


def fetch(url, start, end):
    """Bytes start..end (inclusive) of url."""
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Range": f"bytes={start}-{end}"})
    return urllib.request.urlopen(req, timeout=20)


def size_of(k):
    with SIZES_LOCK:
        if k not in SIZES:
            with fetch(URLS[k], 0, 0) as r:
                m = re.search(r"/(\d+)\s*$", r.headers.get("Content-Range", ""))
                SIZES[k] = int(m.group(1)) if m else int(r.headers.get("Content-Length") or 0)
        return SIZES[k]


class Relay(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def do_HEAD(self):
        self.answer(body=False)

    def do_GET(self):
        self.answer(body=True)

    def answer(self, body):
        m = re.fullmatch(r"/(\d+)", self.path)
        if not m or int(m.group(1)) >= len(URLS):
            self.send_error(404)
            return
        k = int(m.group(1))
        try:
            total = size_of(k)
        except OSError:
            self.send_error(502)
            return
        start, end = 0, total - 1
        asked = re.fullmatch(r"bytes=(\d*)-(\d*)", self.headers.get("Range", "").strip())
        if asked:
            first, last = asked.groups()
            if first:
                start = int(first)
                if last:
                    end = min(int(last), total - 1)
            elif last:  # The last n bytes
                start = max(0, total - int(last))
        if start >= total or start > end:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{total}")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(206 if asked else 200)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(end - start + 1))
        if asked:
            self.send_header("Content-Range", f"bytes {start}-{end}/{total}")
        self.end_headers()
        if not body:
            return
        pos = start
        try:
            while pos <= end:
                before = pos
                with fetch(URLS[k], pos, min(pos + PIECE - 1, end)) as r:
                    while data := r.read(256 * 1024):
                        self.wfile.write(data)
                        pos += len(data)
                if pos == before:  # Nothing came: don't ask again forever
                    break
        except OSError:  # The player went elsewhere (a jump) or stopped, or YouTube did
            self.close_connection = True


def watch_parent(parent):
    while os.getppid() == parent:
        time.sleep(5)
    os._exit(0)


def main():
    if not URLS:
        sys.exit("usage: yt_relay.py <stream url> [<stream url>]")
    server = ThreadingHTTPServer(("127.0.0.1", 0), Relay)
    server.daemon_threads = True
    threading.Thread(target=watch_parent, args=(os.getppid(),), daemon=True).start()
    print(f"PORT {server.server_address[1]}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
