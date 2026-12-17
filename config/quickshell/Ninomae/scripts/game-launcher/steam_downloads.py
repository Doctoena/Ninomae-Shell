#!/usr/bin/env python3
"""Steam's downloads right now, for the game launcher's Downloads panel, without Steam's window.

  steam_downloads.py           → one JSON line (below), then exits
  steam_downloads.py --watch   → a JSON line now and on every change, following Steam as it goes (the
                                 launcher runs this while it's open). Ends when its output is closed

Steam rewrites a game's appmanifest only when its state changes, so the live part comes from its
content log (logs/content_log.txt), which records every state change ("AppID 1422450 state changed :
Update Required,Update Queued,Update Running,"), why a download stopped, and the rate about once a
minute (its times put right when Steam's own time zone data is off from the system's); and from the
download folder filling up (downloading/<id>, or shadercache/<id>/downloads for a shader pre-cache),
measured every couple of seconds for the speed.

  {"steamRunning", "canControl" (pause and resume work: Steam runs with the shell's Millennium plugin),
   "gameRunning" (a Steam game is open: Steam holds downloads), "queuePaused" (every download paused),
   "rate" (bytes a second, -1 when nothing downloads), "history" (recent rates, oldest first),
   "items": [...], "finished": [...]}
  items     what's downloading, queued, paused or waiting, in Steam's order (the one downloading first):
            {"appid", "name", "state", "since" (when Steam logged that state, 0 if it didn't), "progress",
             "toDownload", "eta", "installing", "delayUntil", "error"}
            state: downloading | queued | paused (by you) | error (Steam stopped it: "error" says why, as
            "Missing update files"; resuming retries it) | suspended (held: a game is running, or every
            download is paused) | scheduled (Steam starts it at delayUntil) | waiting (an update that
            starts when you play it) | stopped (Steam isn't running)
  finished  installs and updates done in the last day, newest first: {"appid", "name", "at"}
"""
import functools, glob, json, os, re, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Run with -I, which leaves its own folder out
from launch_watch import manifest_progress  # noqa: E402
from steam_control import available as plugin_available, request as plugin_request, want as plugin_wanted  # noqa: E402

STEAM = os.path.expanduser("~/.local/share/Steam")
LOG = os.path.join(STEAM, "logs", "content_log.txt")
READ_BYTES = 1 << 20  # The last MB of the log to start from: days of state changes, without reading all of it

LINE = re.compile(r"^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\] (.*)$")
STATE = re.compile(r"^AppID (\d+) state changed : (.*)$")
FINISHED = re.compile(r"^AppID (\d+) scheduler finished : removed from schedule \(result No Error")
RATE = re.compile(r"^Current download rate: ([\d.]+) Mbps")
SESSION = re.compile(r"^Client version: ")  # Written each time Steam starts
DELAY = re.compile(r"\(Update delayed for (\d+) secs\)")
CANCELED = re.compile(r"^AppID (\d+) update canceled : .*\(([^()]+)\)\s*$")  # "… (Missing update files)"
ACTIVE = ("Update Required", "Update Queued", "Update Running", "Update Started", "Update Paused")
# The live speed's samples, kept between runs (the feed runs only while the launcher is open): opened again,
# the graph and the speed are there at once instead of after a few new samples
SPEED_FILE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"),
                          "quickshell", "game-launcher", "download_speed.json")
SPEED_KEPT = 600  # Seconds a saved speed is still worth showing
WALK_MAX = 10  # Most seconds between measures of a download's folder, however slow the walk (under _measure's gap)
# Between chunks Steam lists the download as only queued for a moment (mostly 0–10 s): for this long, with nothing
# else downloading, it still counts as the one downloading, so the panel doesn't drop its banner and come back
HOLD = 20
STEAM_LIST_EVERY = 3  # Seconds between asks for Steam's own download list (the plugin), for the unscheduled ones
ORDER = ["downloading", "queued", "error", "suspended", "paused", "scheduled", "waiting", "stopped"]


_libraries = (None, {STEAM})  # (libraryfolders.vdf's mtime, its libraries)


def libraries():
    """Steam's library folders, read again only when libraryfolders.vdf changes"""
    global _libraries
    path = os.path.join(STEAM, "steamapps", "libraryfolders.vdf")
    try:
        mtime = os.path.getmtime(path)
        if mtime != _libraries[0]:
            text = open(path, encoding="utf-8").read()
            _libraries = (mtime, {STEAM, *re.findall(r'"path"\s+"([^"]+)"', text)})
    except OSError:
        pass
    return _libraries[1]


def field(text, key):
    m = re.search(rf'"{key}"\s+"([^"]*)"', text)
    return m[1] if m else ""


@functools.lru_cache(maxsize=64)  # Steam writes many lines a second, all with the same time
def log_time(stamp):
    """A log line's "YYYY-MM-DD HH:MM:SS" as a timestamp, read in the system's time zone; None if it isn't one"""
    try:
        return time.mktime(time.strptime(stamp, "%Y-%m-%d %H:%M:%S"))
    except ValueError:
        return None


def running(pattern, exact=False):
    return subprocess.run(["pgrep", "-x" if exact else "-f", pattern], capture_output=True).returncode == 0


class Log:
    """Steam's content log, read once from its last MB and then followed as it grows"""

    def __init__(self):
        self.latest, self.finished, self.downloaded, self.errors = {}, {}, set(), {}
        self.rate = None  # (time, bytes a second), as Steam last logged it
        self.pos, self.partial = None, b""
        # Seconds to add to the log's times: Steam's runtime carries its own time zone data, which can be
        # behind the system's (a zone that changed its offset) and writes the log hours off
        self.offset = 0

    def update(self):
        """Reads what's new; True if anything was"""
        try:
            stat = os.stat(LOG)
        except OSError:
            return False
        size = stat.st_size
        if self.pos is None or size < self.pos:  # First read, or Steam started a new log
            if self.pos is not None:
                self.__init__()
            self.pos = max(0, size - READ_BYTES)
        if size == self.pos:
            return False
        with open(LOG, "rb") as f:
            f.seek(self.pos)
            data = self.partial + f.read(size - self.pos)
        self.pos = size
        *lines, self.partial = data.split(b"\n")
        lines = [line.decode(errors="replace") for line in lines]
        self._clock(lines, stat.st_mtime)
        for line in lines:
            self._line(line)
        return True

    def _clock(self, lines, written):
        """The log's offset from the system clock: its newest line was written when the file last changed,
        so the gap between the two, to the nearest quarter hour (time zones' steps), is the offset"""
        for line in reversed(lines):
            m = LINE.match(line)
            if m:
                stamp = log_time(m[1])
                if stamp is not None:
                    self.offset = round((written - stamp) / 900) * 900
                return

    def _line(self, line):
        m = LINE.match(line)
        if not m:
            return
        msg = m[2]
        if SESSION.match(msg):
            self.latest.clear()  # An older state can be a leftover Steam never cleared
            return
        s = STATE.match(msg)
        c = None if s else CANCELED.match(msg)
        f = None if s or c else FINISHED.match(msg)
        r = None if s or c or f else RATE.match(msg)
        if not (s or c or f or r):
            return  # Most lines (write gaps, depots…): no need for the time
        at = log_time(m[1])
        if at is None:
            return
        at += self.offset
        if s:
            appid, rest = s[1], s[2]
            states = {p.strip() for p in rest.split(",")}
            if "Update Running" in states:
                self.downloaded.add(appid)
                self.errors.pop(appid, None)  # Going again: whatever stopped it is over
            self.latest[appid] = (at, states, rest, self.errors.get(appid, ""))
        elif c:
            if c[2] not in ("Suspended", "Canceled"):  # Held by Steam, or stopped by you: not errors
                self.errors[c[1]] = c[2]
        elif f:
            if f[1] in self.downloaded:  # Only real downloads: a check that found nothing finishes too
                self.finished[f[1]] = at
                self.downloaded.discard(f[1])
        else:
            self.rate = (at, float(r[1]) * 1e6 / 8)


class Downloads:
    def __init__(self):
        self.log = Log()
        self.progress = {}  # appid → (key it was measured for, progress): measured again when the key changes
        self.speed = {}  # appid → (time, progress) last measured, for the live rate
        self.rate, self.history = -1.0, []
        self._load_speed()
        self.manifests = {}  # path → (mtime, name, StateFlags, BytesToDownload): read again when it changes
        self.checked = 0  # When Steam's processes were last looked at
        self.steam = self.control = self.game = False
        self.last_run = None  # (appid, when) of the last one seen downloading, for HOLD
        self.unscheduled, self.listed_at = {}, 0  # Steam's own list: appid → bytes to download, and when it was asked
        self.deferred = {}  # appid → when Steam starts it, from the same list (its log doesn't say after a restart)
        self.queue = {}  # appid → (its place in Steam's queue, paused), from the same list

    def _load_speed(self):
        """The last run's speed and samples, if they're recent: the download they were for picks them up"""
        try:
            with open(SPEED_FILE) as f:
                saved = json.load(f)
            if time.time() - saved["at"] < SPEED_KEPT:
                self.speed = {saved["appid"]: (saved["at"], saved["progress"])}
                self.rate, self.history = float(saved["rate"]), [float(r) for r in saved["history"]]
        except (OSError, ValueError, KeyError, TypeError):
            pass

    def _save_speed(self, appid, now, progress):
        try:
            os.makedirs(os.path.dirname(SPEED_FILE), exist_ok=True)
            tmp = SPEED_FILE + ".tmp"
            with open(tmp, "w") as f:
                json.dump({"appid": appid, "at": now, "progress": progress, "rate": self.rate, "history": self.history}, f)
            os.replace(tmp, SPEED_FILE)
        except OSError:
            pass

    def _progress(self, appid, path, state, mtime, live):
        """How far it is: measured again when it changes state or Steam rewrites its manifest, and while it
        downloads (live) every couple of seconds, since the download folder is what grows then. That's a
        walk over every file in it, slow for a big download on a FUSE drive (NTFS): one that took long waits
        longer before the next (a fifth of the time at most, up to WALK_MAX apart)"""
        now = time.time()
        cached = self.progress.get(appid)  # (state, mtime, when measured, how long it took, progress)
        if cached and cached[:2] == (state, mtime) and (not live or now - cached[2] < min(WALK_MAX, max(2, cached[3] * 5))):
            return cached[4]
        value = manifest_progress(path)
        if cached and cached[0] == state:
            value = max(value, cached[4])  # Never back: Steam moves finished files out while it commits
        self.progress[appid] = (state, mtime, now, time.time() - now, value)
        return value

    def _manifest(self, path, appid):
        """(mtime, name, StateFlags, BytesToDownload) of an appmanifest, or None if it's gone"""
        try:
            mtime = os.path.getmtime(path)
            cached = self.manifests.get(path)
            if cached and cached[0] == mtime:
                return cached
            text = open(path, encoding="utf-8", errors="replace").read()
        except OSError:
            self.manifests.pop(path, None)
            return None
        info = (mtime, field(text, "name") or appid, int(field(text, "StateFlags") or 0), int(field(text, "BytesToDownload") or 0))
        self.manifests[path] = info
        return info

    def snapshot(self):
        now = time.time()
        self.log.update()
        if now - self.checked >= 4:  # Processes: a few seconds out is fine
            self.checked = now
            self.steam = running("steam", exact=True)
            self.control = self.steam and plugin_available()
            self.game = self.steam and running("SteamLaunch AppId=")
        items, names = [], {}
        for lib in libraries():
            for path in glob.glob(os.path.join(lib, "steamapps", "appmanifest_*.acf")):
                appid = re.search(r"(\d+)\.acf$", path)[1]
                info = self._manifest(path, appid)
                if not info:
                    continue
                mtime, names[appid], flags, to_download = info
                entry = self.log.latest.get(appid)
                error, since = "", 0
                if entry and any(a in entry[1] for a in ACTIVE):
                    at, states, rest, error = entry
                    delay = DELAY.search(rest)
                    if not self.steam: state = "stopped"
                    elif "Update Paused" in states: state = "error" if error else "paused"
                    elif "(Suspended)" in rest: state = "suspended"
                    elif "Update Running" in states: state = "downloading"
                    elif delay: state = "scheduled"
                    elif "Update Queued" in states: state = "queued"
                    else: state = "waiting"
                    delay_until = at + int(delay[1]) if delay else 0
                    since = at
                elif flags & (2 | 512) and (not entry or mtime > entry[0] + 1):  # Not in the log since Steam started,
                    # or the manifest's newer than what it last said there: the manifest's word
                    state = "stopped" if not self.steam else "paused" if flags & 512 else "waiting"
                    delay_until = 0
                else:
                    continue
                progress = self._progress(appid, path, state, mtime, state == "downloading") if state != "waiting" else -1
                item = {
                    "appid": appid, "name": names[appid], "state": state, "since": since,
                    "progress": round(progress, 4) if progress >= 0 else -1,
                    "toDownload": to_download,
                    "installing": not flags & 4, "delayUntil": delay_until,
                    "error": error if state == "error" else "", "eta": -1,
                }
                items.append(item)
        # Updates in Steam's own list that it hasn't queued or scheduled (its Downloads page's "Unscheduled"): Steam
        # doesn't always write those to the log or the manifest, so they come from the plugin
        self._steam_list(now)
        from_log = {i["appid"] for i in items}
        # Steam's list is the word on the queue: its log keeps old lines (a "Suspended" from hours ago) and a
        # manifest's flags lag, so where they disagree the list decides, or the state flips with each
        for i in items:
            appid, state = i["appid"], i["state"]
            i["queue"] = self.queue.get(appid, (999, False))[0]
            if state in ("downloading", "error", "stopped"):
                continue
            if appid in self.deferred:  # Scheduled, though the log hasn't said so
                i["state"], i["delayUntil"] = "scheduled", self.deferred[appid]
            elif appid in self.unscheduled:  # No place in the queue: Steam's Unscheduled
                i["state"], i["progress"] = "waiting", -1
            elif appid in self.queue and not (state == "suspended" and (self.game or self.queue[appid][0] == 0)):
                # In line: paused or queued. Except a suspended one at the queue's head: the whole queue is paused
                # (the pause button's EnableAllDownloads), which Steam's list doesn't mark on the game, so it'd read
                # as queued (and, just after it ran, as downloading again for HOLD)
                i["state"] = "paused" if self.queue[appid][1] else "queued"
        for appid, to_download in self.unscheduled.items():
            if appid not in from_log and appid in names:
                items.append({"appid": appid, "name": names[appid], "state": "waiting", "since": 0, "progress": -1, "queue": 999,
                              "toDownload": to_download, "installing": False, "delayUntil": 0, "error": "", "eta": -1})
        running_now = [i for i in items if i["state"] == "downloading"]
        held = self.last_run and now - self.last_run[1] < HOLD and not running_now
        if held:  # Between chunks: still the one downloading
            running_now = [i for i in items if i["appid"] == self.last_run[0] and i["state"] == "queued"]
            for i in running_now:
                i["state"] = "downloading"
        # The one being downloaded, for the speed: Steam can list two as running (a game and its redistributables,
        # which show no progress): the one it was already, else the one that has some, then the latest to start
        last = self.last_run[0] if self.last_run else None
        current = max(running_now, key=lambda i: (i["appid"] == last, i["progress"] >= 0 and i["toDownload"] > 0, i["since"]), default=None)
        if current:
            current["current"] = True
            if not held:
                self.last_run = (current["appid"], now)
        items.sort(key=lambda i: (ORDER.index(i["state"]), not i.get("current"), i["delayUntil"], i["queue"], i["name"].lower()))
        listed = {i["appid"] for i in items}
        self.progress = {a: p for a, p in self.progress.items() if a in listed}  # Forget the ones that left
        self._measure(current, now)
        if current and self.rate > 0 and current["toDownload"] > 0 and current["progress"] >= 0:
            current["eta"] = round(current["toDownload"] * (1 - current["progress"]) / self.rate)
        done = sorted(((a, t) for a, t in self.log.finished.items() if now - t < 86400 and a in names
                       and a not in listed), key=lambda x: -x[1])[:8]
        return {
            "steamRunning": self.steam,
            "canControl": self.control,
            "gameRunning": self.game,
            "queuePaused": any(i["state"] == "suspended" for i in items) and not self.game and current is None,
            "rate": round(self.rate) if current and self.rate > 0 else -1,
            "history": [round(r) for r in self.history] if current else [],
            "items": items,
            "finished": [{"appid": a, "name": names[a], "at": t} for a, t in done],
        }

    def _steam_list(self, now):
        """Steam's unscheduled updates, asked of the plugin every few seconds (kept from the last ask between)"""
        if not self.control:
            self.unscheduled, self.deferred, self.queue = {}, {}, {}
            return
        if now - self.listed_at < STEAM_LIST_EVERY:
            return
        self.listed_at = now
        value, error = plugin_request("downloads", timeout=2)
        if error is None and isinstance(value, list):
            self.unscheduled = {str(t["appid"]): int(t.get("total") or 0) for t in value
                                if not t.get("active") and not t.get("completed") and t.get("queue_index", -1) == -1
                                and not t.get("deferred_time")}
            self.deferred = {str(t["appid"]): int(t["deferred_time"]) for t in value
                             if not t.get("completed") and t.get("deferred_time")}
            self.queue = {str(t["appid"]): (t["queue_index"], bool(t.get("paused"))) for t in value
                          if not t.get("active") and not t.get("completed") and t.get("queue_index", -1) >= 0}

    def _measure(self, current, now):
        """The live rate: how fast the download's progress moves, as network bytes (the folder fills with
        uncompressed data: progress times the download's size is what came over the network). Smoothed,
        a sample each time it's measured for the panel's graph. Steam's own logged rate until then.
        Between chunks Steam lists the download as queued for a moment: its samples and graph are kept, and
        go only when another game downloads"""
        if not current:
            self.rate = -1.0
            return
        appid, progress = current["appid"], current["progress"]
        at = self.progress[appid][2] if appid in self.progress else now  # When that progress was measured
        last = self.speed.get(appid)
        if last is None:
            self.speed = {appid: (at, progress)}
            self.history = []
            logged = self.log.rate
            self.rate = logged[1] if logged and now - logged[0] < 120 else -1.0
            return
        if at - last[0] > 20:  # Back after a gap (queued between chunks): measure from here, not across it
            self.speed[appid] = (at, progress)
            return
        if at - last[0] >= 2 and progress > last[1] or at - last[0] >= 6:
            measured = max(0.0, (progress - last[1]) * current["toDownload"] / (at - last[0]))
            self.rate = measured if self.rate < 0 else self.rate * 0.6 + measured * 0.4
            self.speed[appid] = (at, progress)
            self.history = (self.history + [self.rate])[-30:]
            self._save_speed(appid, at, progress)


def main():
    downloads = Downloads()
    if sys.argv[1:] != ["--watch"]:
        print(json.dumps(downloads.snapshot()))
        return
    last = None
    while True:
        plugin_wanted()  # The launcher is open: its buttons get the plugin's quick checks
        snap = downloads.snapshot()
        out = json.dumps(snap)
        if out != last:
            print(out, flush=True)
            last = out
        time.sleep(1 if snap["rate"] > 0 or any(i["state"] == "downloading" for i in snap["items"]) else 2)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
