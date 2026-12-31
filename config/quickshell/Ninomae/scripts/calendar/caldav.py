#!/usr/bin/env python3
"""The calendar window's link to your CalDAV server (Radicale, Nextcloud, iCloud…), standard library only.

The address, username and password are read from the keyring (Settings → Calendar keeps them there, under
"calendar"), so they never pass through the command line. NINOMAE_CALDAV_URL (_USER, _PASSWORD) use another server.

    caldav.py events START END   your calendars, and their events from START to END (YYYY-MM-DD, END not included)
    caldav.py add HREF           adds the event read from stdin as JSON to the calendar at HREF:
                                 {"title", "place", "notes", "alarm", "allDay", "start", "end", "uid", "repeat", "born"}:
                                 "alarm": a reminder that many minutes before it starts (-1 or left out: none), or "alarms": a list of them. All day, dates
                                 (YYYY-MM-DD, end not included), else times in ms since 1970. "repeat" (optional):
                                 {"freq": DAILY | WEEKLY | MONTHLY | YEARLY, "interval": every N, "count": N times, 0
                                 for ever, "byday": daily only on these weekdays ["MO", "TU", ...]}, on the start's
                                 weekday / day of the month. "born": a birthday's year born (X-NINOMAE-BORN). A uid
                                 already there: it's added
    caldav.py update             changes the event read from stdin ({"href", "etag", "repeats", "recurrence"} as
                                 `events` gave them, the fields as for add, and "origStart", its start as it was): its
                                 name, where, when, and "notes" and "alarm" when given. One that repeats, "scope": "one" (that day's, an exception kept
                                 in the event) or "all" (the whole series moved by as much as that one moved)
    caldav.py delete             deletes the event read from stdin ({"href", "etag"}): every repeat, or with
                                 "scope": "one" and its "recurrence", that day's only (a date skipped)
    caldav.py rule               the repeat of the event read from stdin ({"href"}): {"repeat": {"freq", "interval",
                                 "count", "byday", "until"} or null}. An update with "repeat" (all of a series, or one
                                 that doesn't repeat yet) sets it: {} stops it repeating
    caldav.py search TEXT        events from a year back to a year ahead whose name, place or notes have TEXT in them

Each event from `events` has "alarms" (its reminders, minutes before it starts, soonest first; "alarm" the first, -1:
none), "born" (a birthday's year born, else 0) and "recurrence" when it repeats: the day it was meant to be (YYYYMMDD, or a UTC time
YYYYMMDDTHHMMSSZ), as RECURRENCE-ID names it. Changes print the event file's new "etag" (when the server gives one).

Prints one line of JSON: {"ok": true, …} or {"ok": false, "error": "what went wrong, for the window"}, with
"offline": true when the server couldn't be reached (the window keeps the change, to send it later). An ETag that
no longer matches (changed on the server since) is refused, not written over.
"""
import base64
import calendar as cal
import http.client
import json
import os
import re
import subprocess
import sys
import urllib.parse
import uuid
import xml.etree.ElementTree as ET
from datetime import UTC, date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

NS = {"d": "DAV:", "c": "urn:ietf:params:xml:ns:caldav", "a": "http://apple.com/ns/ical/"}
KEYRING = Path(__file__).resolve().parent.parent / "keyring" / "try_lookup.sh"


class Problem(Exception):
    """Something to tell the user, as it's worded. `offline`: the server couldn't be reached, worth trying later.
    `status`: the server's answer that it was (412: the file isn't as you last saw it)."""

    def __init__(self, text, offline=False, status=0):
        super().__init__(text)
        self.offline = offline
        self.status = status


def credentials():
    if os.environ.get("NINOMAE_CALDAV_URL"):  # For trying it on a test server, the keyring left alone
        return os.environ["NINOMAE_CALDAV_URL"], os.environ.get("NINOMAE_CALDAV_USER", ""), os.environ.get("NINOMAE_CALDAV_PASSWORD", "")
    run = subprocess.run([str(KEYRING)], capture_output=True, text=True, timeout=15, check=False)
    if run.returncode == 2:
        raise Problem("The keyring is locked")
    try:
        data = json.loads(run.stdout).get("calendar", {}) if run.returncode == 0 else {}
    except ValueError:
        data = {}
    url = (data.get("url") or "").strip()
    if not url:
        raise Problem("not set up")
    if "://" not in url:
        url = "https://" + url
    return url if url.endswith("/") else url + "/", data.get("username", ""), data.get("password", "")


class Server:
    def __init__(self, url, user, password):
        self.url = url
        self.auth = "Basic " + base64.b64encode(f"{user}:{password}".encode()).decode() if user else None
        self.conn, self.origin = None, None
        self.etag = ""  # The last answer's ETag: a file's new one, after it's written

    def connect(self, parts):
        """One connection to the server, kept for every request: each new one through a tunnel cost ~0.5 s"""
        origin = (parts.scheme, parts.netloc)
        if self.conn is None or self.origin != origin:
            if self.conn:
                self.conn.close()
            kind = http.client.HTTPSConnection if parts.scheme == "https" else http.client.HTTPConnection
            self.conn, self.origin = kind(parts.netloc, timeout=20), origin
        return self.conn

    def request(self, method, url, body=None, headers=None, redirects=3):
        parts = urllib.parse.urlsplit(url)
        path = urllib.parse.urlunsplit(("", "", parts.path or "/", parts.query, ""))
        sent = {
            # A name of its own: Cloudflare (a server behind a tunnel) turns away Python's own "Python-urllib" (error 1010)
            "User-Agent": "Ninomae-Calendar/1.0 (CalDAV)",
            **({"Authorization": self.auth} if self.auth else {}),
            **(headers or {}),
        }
        data = body.encode() if isinstance(body, str) else body
        for attempt in (1, 2):  # Once more on a fresh connection, if the server had closed the kept one
            try:
                conn = self.connect(parts)
                conn.request(method, path, body=data, headers=sent)
                res = conn.getresponse()
                content = res.read()
                break
            except (http.client.RemoteDisconnected, BrokenPipeError, ConnectionResetError) as e:
                self.conn = None
                if attempt == 2:
                    raise Problem(f"{parts.hostname} closed the connection ({e})", offline=True) from None
            except TimeoutError:
                raise Problem(f"{parts.hostname} didn't answer in time", offline=True) from None
            except OSError as e:  # Not found, refused, no network, a certificate it can't trust…
                self.conn = None
                raise Problem(f"Can't reach {parts.netloc}: {getattr(e, 'strerror', None) or e}", offline=True) from None
        if res.status in (301, 302, 307, 308) and redirects > 0 and res.getheader("Location"):
            return self.request(method, urllib.parse.urljoin(url, res.getheader("Location")), body, headers, redirects - 1)
        if res.status == 401:
            raise Problem("Wrong username or password")
        if res.status == 403:
            text = content[:200].decode(errors="replace")
            if "error code: 10" in text:  # Cloudflare's own refusals (1010, 1020…): its firewall, not the server
                raise Problem(f"Cloudflare blocked it ({text.strip()})")
            raise Problem("The server didn't allow that")
        if res.status == 404 and method != "DELETE":
            raise Problem("Nothing at that address. Check the path")
        if res.status == 412:
            raise Problem("It was changed somewhere else since. Sync and try again", status=412)
        if res.status in (502, 503, 504) or 520 <= res.status <= 530:  # Down, or Cloudflare's tunnel without it
            raise Problem(f"{parts.hostname} is down for now ({res.status})", offline=True)
        if res.status >= 400 and res.status != 404:
            raise Problem(f"The server said {res.status} {res.reason}")
        self.etag = res.getheader("ETag") or ""
        return res.status, content

    def xml(self, method, url, body, depth):
        _, data = self.request(method, url, body, {"Depth": str(depth), "Content-Type": "application/xml; charset=utf-8"})
        try:
            return ET.fromstring(data)
        except ET.ParseError:
            raise Problem("That address isn't a CalDAV server") from None

    PROPS = """<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:a="http://apple.com/ns/ical/">
        <d:prop><d:resourcetype/><d:displayname/><a:calendar-color/><d:current-user-privilege-set/>
        <c:supported-calendar-component-set/><d:current-user-principal/><c:calendar-home-set/></d:prop></d:propfind>"""

    def find_calendars(self):
        """The calendars at the address: your calendars' folder, the server's root (it's asked where yours are), or one
        calendar, and then the others beside it in your account too (a calendar made later shows without a new address)."""
        root = self.xml("PROPFIND", self.url, self.PROPS, 0)
        one = root.find(".//d:resourcetype/c:calendar", NS) is not None
        home = root.find(".//c:calendar-home-set/d:href", NS)
        if home is None:
            principal = root.find(".//d:current-user-principal/d:href", NS)
            if principal is not None:
                found = self.xml("PROPFIND", urllib.parse.urljoin(self.url, principal.text.strip()), self.PROPS, 0)
                home = found.find(".//c:calendar-home-set/d:href", NS)
        if home is not None:
            home_url = urllib.parse.urljoin(self.url, home.text.strip())
        else:  # A calendar's folder holds its neighbours (Radicale's /user/calendar/ → /user/)
            home_url = urllib.parse.urljoin(self.url, "..") if one else self.url
        if not one:
            return self.calendars_in(self.xml("PROPFIND", home_url, self.PROPS, 1), home_url)
        this = self.calendars_in(root, self.url)
        try:
            others = self.calendars_in(self.xml("PROPFIND", home_url, self.PROPS, 1), home_url)
        except Problem:
            return this  # Only that one can be read: it alone
        hrefs = {c["href"] for c in others}
        return others + [c for c in this if c["href"] not in hrefs]  # The address's own one, if its folder hid it

    @staticmethod
    def calendars_in(root, url):
        found = []
        for response in root.findall("d:response", NS):
            if response.find(".//d:resourcetype/c:calendar", NS) is None:
                continue
            kinds = [c.get("name") for c in response.findall(".//c:supported-calendar-component-set/c:comp", NS)]
            if kinds and "VEVENT" not in kinds:
                continue  # A to-do list
            href = urllib.parse.urljoin(url, response.find("d:href", NS).text.strip())
            name = (response.findtext(".//d:displayname", "", NS) or "").strip()
            colour = (response.findtext(".//a:calendar-color", "", NS) or "").strip()
            privileges = response.find(".//d:current-user-privilege-set", NS)
            writable = privileges is None or any(
                privileges.find(f".//d:privilege/d:{p}", NS) is not None for p in ("write", "write-content", "all"))
            found.append({
                "href": href,
                "name": name or urllib.parse.unquote(href.rstrip("/").rsplit("/", 1)[-1]),
                "colour": colour[:7] if re.fullmatch(r"#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?", colour) else "",
                "readOnly": not writable,
            })
        return found

    def events(self, href, start, end):
        """The calendar's events from start to end, repeats expanded by the server (and here, if it didn't)."""
        utc = lambda day: datetime.combine(day, datetime.min.time()).astimezone().astimezone(UTC).strftime("%Y%m%dT%H%M%SZ")
        s, e = utc(start), utc(end)  # Your days, from your midnight
        query = f"""<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
            <d:prop><d:getetag/><c:calendar-data><c:expand start="{s}" end="{e}"/></c:calendar-data></d:prop>
            <c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">
            <c:time-range start="{s}" end="{e}"/></c:comp-filter></c:comp-filter></c:filter></c:calendar-query>"""
        root = self.xml("REPORT", href, query, 1)
        out = []
        for response in root.findall("d:response", NS):
            data = response.find(".//c:calendar-data", NS)
            if data is None:
                continue
            where = {"href": urllib.parse.urljoin(href, response.findtext("d:href", "", NS).strip()),
                     "etag": (response.findtext(".//d:getetag", "", NS) or "").strip()}
            events = parse_events(data.text or "")
            repeats = any(e.get("rrule") or "recurrence" in e for e in events)
            # Days changed on their own, sent beside the series (a server that didn't expand it): not twice
            changed = {canon(e["recurrence"]) for e in events if "recurrence" in e}
            for event in events:
                for o in occurrences(event, start, end):
                    if "recurrence" not in event and o["recurrence"] in changed:
                        continue
                    out.append({**o, **where, "repeats": repeats})
        return out


# ── iCalendar ──

def unfold(text):
    return re.sub(r"\r?\n[ \t]", "", text).splitlines()


def unescape(value):
    text = re.sub(r"\\(.)", lambda m: "\n" if m.group(1) in "nN" else m.group(1), value)
    # Some apps escape twice ("High St\\\, London" on the server): the commas and semicolons still escaped after one pass
    return re.sub(r"\\([,;])", r"\1", text)


def parse_line(line):
    name_params, _, value = line.partition(":")
    name, *params = name_params.split(";")
    return name.upper(), dict(p.split("=", 1) for p in params if "=" in p), value


def parse_time(value, params):
    """(datetime or date, all day?). Times come back in your local time zone."""
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", value):
        return datetime.strptime(value[:8], "%Y%m%d").date(), True
    moment = datetime.strptime(value[:15], "%Y%m%dT%H%M%S")
    if value.endswith("Z"):
        moment = moment.replace(tzinfo=UTC)
    elif "TZID" in params:
        try:
            moment = moment.replace(tzinfo=ZoneInfo(params["TZID"].strip('"')))
        except (ZoneInfoNotFoundError, ValueError):
            pass  # A zone Python doesn't know (Outlook's own names): taken as local time
    return moment.astimezone(), False  # A time without a zone is your local time


def parse_duration(value):
    m = re.fullmatch(r"([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", value)
    if not m:
        return timedelta(0)
    sign = -1 if m.group(1) == "-" else 1
    w, d, h, mi, s = (int(g or 0) for g in m.groups()[1:])
    return sign * timedelta(weeks=w, days=d, hours=h, minutes=mi, seconds=s)


def parse_events(text):
    events, current, depth = [], None, 0
    for line in unfold(text):
        name, params, value = parse_line(line)
        if name == "BEGIN":
            if value.upper() == "VEVENT":
                current, depth = {"exdates": set()}, 0
            elif current is not None:
                depth += 1  # An alarm inside the event: its lines aren't the event's (but its trigger is kept)
            continue
        if name == "END":
            if value.upper() == "VEVENT" and current is not None:
                if "start" in current:
                    events.append(current)
                current = None
            elif current is not None:
                depth -= 1
            continue
        if current is not None and depth == 1 and name == "TRIGGER":
            if params.get("VALUE", "").upper() != "DATE-TIME" and params.get("RELATED", "START").upper() == "START":
                current.setdefault("alarms", set()).add(max(0, round(-parse_duration(value).total_seconds() / 60)))
            continue
        if current is None or depth > 0:
            continue
        if name == "SUMMARY":
            current["title"] = unescape(value)
        elif name == "LOCATION":
            current["place"] = unescape(value)
        elif name == "DESCRIPTION":
            current["notes"] = unescape(value).strip()
        elif name == "UID":
            current["uid"] = value
        elif name == "RECURRENCE-ID":
            current["recurrence"] = parse_time(value, params)[0]  # One of a repeating event's, sent on its own
        elif name == "DTSTART":
            current["start"], current["allDay"] = parse_time(value, params)
        elif name == "DTEND":
            current["end"], _ = parse_time(value, params)
        elif name == "DURATION":
            current["duration"] = parse_duration(value)
        elif name == "RRULE":
            current["rrule"] = dict(p.split("=", 1) for p in value.split(";") if "=" in p)
        elif name == "EXDATE":
            for v in value.split(","):
                current["exdates"].add(parse_time(v, params)[0])
        elif name == "X-NINOMAE-BORN" and value.strip().isdigit():
            current["born"] = int(value)  # A birthday: the year they were born
        elif name == "STATUS" and value.upper() == "CANCELLED":
            current["cancelled"] = True
    for e in events:
        if "end" not in e:
            e["end"] = e["start"] + e.get("duration", timedelta(days=1) if e["allDay"] else timedelta(0))
    return [e for e in events if not e.get("cancelled")]


WEEKDAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]


def add_months(day, months):
    y, m = divmod(day.month - 1 + months, 12)
    y += day.year
    return day.replace(year=y, month=m + 1, day=min(day.day, cal.monthrange(y, m + 1)[1]))


def occurrences(event, start, end):
    """The event's times from start to end. A server that expands repeats sends each as its own event already; for
    one that doesn't, the usual repeats (daily, weekly on given days, monthly, yearly; every N; a count or an end)"""
    rule, first, length = event.get("rrule"), event["start"], event["end"] - event["start"]
    if not rule:
        times = [first]
    else:
        freq, every = rule.get("FREQ", ""), max(1, int(rule.get("INTERVAL", "1")))
        count = int(rule["COUNT"]) if "COUNT" in rule else None
        until = parse_time(rule["UNTIL"], {})[0] if "UNTIL" in rule else None
        if isinstance(until, datetime) and not isinstance(first, datetime):
            until = until.date()
        elif until is not None and not isinstance(until, datetime) and isinstance(first, datetime):
            until = datetime.combine(until, datetime.max.time()).astimezone()
        days = [WEEKDAYS.index(d[-2:]) for d in rule.get("BYDAY", "").split(",") if d[-2:] in WEEKDAYS]
        times, n, step = [], 0, 0
        last = datetime.combine(end, datetime.min.time()) if isinstance(first, datetime) else end
        if isinstance(first, datetime):
            last = last.astimezone()
        while step < 20000:
            if freq == "DAILY":  # Only on its BYDAY weekdays, if it has them (the first always counts)
                t = first + timedelta(days=step * every)
                batch = [t] if step == 0 or not days or t.weekday() in days else []
            elif freq == "WEEKLY":
                week = first + timedelta(weeks=step * every)
                monday = week - timedelta(days=week.weekday())
                batch = sorted(monday + timedelta(days=d) for d in (days or [first.weekday()]))
                batch = [t for t in batch if t >= first]
            elif freq == "MONTHLY":
                batch = [add_months(first, step * every)]
            elif freq == "YEARLY":
                batch = [add_months(first, 12 * step * every)]
            else:
                batch = [first] if step == 0 else []
            if not batch and step > 0 and freq != "DAILY":  # A daily one with days left out has empty days
                break
            done = False
            for t in batch:
                if (until is not None and t > until) or (count is not None and n >= count) or t >= last:
                    done = True
                    break
                n += 1
                times.append(t)
            if done:
                break
            step += 1
    out = []
    for t in times:
        if t in event["exdates"]:
            continue
        recurrence = canon(event["recurrence"]) if "recurrence" in event else canon(t) if rule else ""
        finish = t + length
        if event["allDay"]:
            if finish <= start or t >= end:
                continue
            out.append({"allDay": True, "start": t.isoformat(), "end": finish.isoformat()})
        else:
            if finish.date() < start or t.date() >= end:
                continue
            out.append({"allDay": False, "start": int(t.timestamp() * 1000), "end": int(finish.timestamp() * 1000)})
        out[-1].update(recurrence=recurrence, title=event.get("title", "(No title)"), place=event.get("place", ""), notes=event.get("notes", "")[:2000],
                       alarm=min(event.get("alarms") or {-1}), alarms=sorted(event.get("alarms") or []), uid=event.get("uid", ""),
                       born=event.get("born", 0))
    return out


def canon(moment):
    """A day or time as one string, to compare and to name a repeat by: YYYYMMDD, else YYYYMMDDTHHMMSSZ."""
    if isinstance(moment, datetime):
        return moment.astimezone(UTC).strftime("%Y%m%dT%H%M%SZ")
    return moment.strftime("%Y%m%d")


def from_canon(text):
    if len(text) == 8:
        return datetime.strptime(text, "%Y%m%d").date()
    return datetime.strptime(text, "%Y%m%dT%H%M%SZ").replace(tzinfo=UTC)


def time_line(name, moment, params, value):
    """NAME:moment, written as the line it's like was (a day; a time in its zone; UTC; your local time)."""
    if not isinstance(moment, datetime):
        return f"{name};VALUE=DATE:{moment:%Y%m%d}"
    if "TZID" in params:
        tzid = params["TZID"].strip('"')
        try:
            return f"{name};TZID={params['TZID']}:{moment.astimezone(ZoneInfo(tzid)):%Y%m%dT%H%M%S}"
        except (ZoneInfoNotFoundError, ValueError):
            pass
    if value.endswith("Z") or not value:
        return f"{name}:{moment.astimezone(UTC):%Y%m%dT%H%M%SZ}"
    return f"{name}:{moment.astimezone():%Y%m%dT%H%M%S}"  # Floating: your local time


def escape(text):
    return text.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")


def fold(line):
    """Lines over 75 bytes go on in the next, after a space."""
    raw, out = line.encode(), []
    while len(raw) > 75:
        cut = 75 if not out else 74
        while cut > 0 and (raw[cut] & 0xC0) == 0x80:
            cut -= 1  # Not inside a character
        out.append(raw[:cut].decode())
        raw = raw[cut:]
    out.append(raw.decode())
    return "\r\n ".join(out)


def time_lines(event):
    """DTSTART and DTEND for the event as the window sends it."""
    if event.get("allDay"):
        s = date.fromisoformat(event["start"])
        e = date.fromisoformat(event.get("end") or "") if event.get("end") else s + timedelta(days=1)
        times = [f"DTSTART;VALUE=DATE:{s:%Y%m%d}", f"DTEND;VALUE=DATE:{max(e, s + timedelta(days=1)):%Y%m%d}"]
    else:
        utc = lambda ms: datetime.fromtimestamp(ms / 1000, UTC).strftime("%Y%m%dT%H%M%SZ")
        times = [f"DTSTART:{utc(event['start'])}", f"DTEND:{utc(max(event['end'], event['start']))}"]
    return times


def stamp():
    return datetime.now(UTC).strftime("%Y%m%dT%H%M%SZ")


def alarms_of(event):
    """The reminders asked for: `alarms` (a list), else `alarm` (one; -1, none), minutes before it starts."""
    if event.get("alarms") is not None:
        return sorted({int(m) for m in event["alarms"] if int(m) >= 0})
    minutes = int(event.get("alarm", -1) if event.get("alarm") is not None else -1)
    return [minutes] if minutes >= 0 else []


def alarm_lines(event):
    """Each reminder as a notification that many minutes before it starts."""
    text = escape(event.get("title", "").strip() or "Reminder")
    return [line for minutes in alarms_of(event)
            for line in ("BEGIN:VALARM", "ACTION:DISPLAY", f"DESCRIPTION:{text}", f"TRIGGER:-PT{minutes}M", "END:VALARM")]


def rule_line(repeat):
    """An RRULE from {"freq", "interval", "count", "byday", "until"} (None for none)."""
    if (repeat or {}).get("freq") not in ("DAILY", "WEEKLY", "MONTHLY", "YEARLY"):
        return None
    rule = [f"FREQ={repeat['freq']}"]
    if int(repeat.get("interval") or 1) > 1:
        rule.append(f"INTERVAL={int(repeat['interval'])}")
    days = [d for d in repeat.get("byday") or [] if d in WEEKDAYS]
    if repeat["freq"] == "DAILY" and 0 < len(days) < 7:
        rule.append("BYDAY=" + ",".join(days))
    if int(repeat.get("count") or 0) > 0:
        rule.append(f"COUNT={int(repeat['count'])}")
    elif re.fullmatch(r"\d{8}(T\d{6}Z?)?", str(repeat.get("until") or "")):
        rule.append(f"UNTIL={repeat['until']}")
    return "RRULE:" + ";".join(rule)


def rule_of(text):
    """The repeat of the file's series, as the card shows it (None: it doesn't repeat)."""
    blocks = [b for b in split_events(text) if isinstance(b, list)]
    master = master_of(blocks) if blocks else None
    value = master and get(master, "RRULE")
    if not value:
        return None
    rule = dict(p.split("=", 1) for p in value[1].split(";") if "=" in p)
    return {"freq": rule.get("FREQ", ""), "interval": int(rule.get("INTERVAL", "1") or 1), "count": int(rule.get("COUNT", "0") or 0),
            "byday": [d[-2:] for d in rule.get("BYDAY", "").split(",") if d[-2:] in WEEKDAYS], "until": rule.get("UNTIL", ""),
            "other": sorted(k for k in rule if k not in ("FREQ", "INTERVAL", "COUNT", "BYDAY", "UNTIL", "WKST"))}


def build_event(event, uid):
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Ninomae//Calendar//EN", "BEGIN:VEVENT",
             f"UID:{uid}", f"DTSTAMP:{stamp()}", *time_lines(event), f"SUMMARY:{escape(event['title'].strip())}"]
    if event.get("place", "").strip():
        lines.append(f"LOCATION:{escape(event['place'].strip())}")
    if event.get("notes", "").strip():
        lines.append(f"DESCRIPTION:{escape(event['notes'].strip())}")
    lines += born_lines(event)
    rule = rule_line(event.get("repeat"))
    if rule:
        lines.append(rule)
    lines += alarm_lines(event) + ["END:VEVENT", "END:VCALENDAR"]
    return "\r\n".join(fold(line) for line in lines) + "\r\n"


# ── Changing an event file ──

def split_events(text):
    """The file's lines, each event (a VEVENT at the top) as a list of its own lines, where it was."""
    out, block, depth = [], None, 0
    for line in unfold(text):
        name, _, value = parse_line(line)
        if block is None:
            if name == "BEGIN" and value.upper() == "VEVENT":
                block, depth = [line], 0
            else:
                out.append(line)
            continue
        block.append(line)
        if name == "BEGIN":
            depth += 1
        elif name == "END":
            if depth == 0:
                out.append(block)
                block = None
            else:
                depth -= 1
    return out


def join_events(items):
    lines = [line for item in items for line in (item if isinstance(item, list) else [item])]
    return "\r\n".join(fold(line) for line in lines) + "\r\n"


def own_lines(block):
    """The event's own lines (not its alarms'): (index, name, params, value)."""
    found, depth = [], 0
    for i, line in enumerate(block[1:-1], 1):
        name, params, value = parse_line(line)
        if name == "BEGIN":
            depth += 1
        elif name == "END":
            depth -= 1
        elif depth == 0:
            found.append((i, name, params, value))
    return found


def get(block, name):
    return next(((p, v) for _, n, p, v in own_lines(block) if n == name), None)


def replace(block, drop, add):
    """The event with its own lines named in `drop` taken out, `add` put in at its end."""
    gone = {i for i, n, _, _ in own_lines(block) if n in drop}
    kept = [line for i, line in enumerate(block) if i not in gone]
    return kept[:-1] + add + kept[-1:]


NAMING = {"SUMMARY", "LOCATION", "DTSTAMP", "LAST-MODIFIED", "SEQUENCE"}
TIMES = {"DTSTART", "DTEND", "DURATION"}


def dropped(event):
    """The lines a change writes again: notes and the year born only when they're part of it."""
    return NAMING | ({"DESCRIPTION"} if "notes" in event else set()) | ({"X-NINOMAE-BORN"} if "born" in event else set())


def born_lines(event):
    """A birthday's year born (0 or left out: not a birthday)."""
    born = int(event.get("born") or 0)
    return [f"X-NINOMAE-BORN:{born}"] if born > 0 else []


def with_alarm(block, event):
    """The event with its reminders replaced by those asked for, when `alarm` or `alarms` is part of the change."""
    if "alarm" not in event and "alarms" not in event:
        return block
    out, skip = [], False
    for line in block:
        name, _, value = parse_line(line)
        if name == "BEGIN" and value.upper() == "VALARM":
            skip = True
        elif skip and name == "END" and value.upper() == "VALARM":
            skip = False
        elif not skip:
            out.append(line)
    return out[:-1] + alarm_lines(event) + out[-1:]


def naming(block, event):
    """Its new name, where and notes, and the stamps that say it's changed."""
    sequence = get(block, "SEQUENCE")
    lines = [f"SUMMARY:{escape(event['title'].strip())}", f"DTSTAMP:{stamp()}", f"LAST-MODIFIED:{stamp()}",
             f"SEQUENCE:{int(sequence[1]) + 1 if sequence and sequence[1].strip().isdigit() else 1}"]
    if event.get("place", "").strip():
        lines.append(f"LOCATION:{escape(event['place'].strip())}")
    if event.get("notes", "").strip():
        lines.append(f"DESCRIPTION:{escape(event['notes'].strip())}")
    return lines + born_lines(event)


def recurrence_of(block):
    found = get(block, "RECURRENCE-ID")
    return canon(parse_time(found[1], found[0])[0]) if found else None


def master_of(items):
    master = next((b for b in items if isinstance(b, list) and recurrence_of(b) is None), None)
    if master is None or get(master, "DTSTART") is None:
        raise Problem("Only some days of this event are in your calendar. Change it where it was made")
    return master


def new_times(event):
    """The event's new start and end, as dates (all day) or times."""
    if event.get("allDay"):
        s = date.fromisoformat(event["start"])
        return s, max(date.fromisoformat(event["end"]), s + timedelta(days=1))
    to = lambda ms: datetime.fromtimestamp(ms / 1000, UTC).astimezone()
    return to(event["start"]), to(max(event["end"], event["start"]))


def shift_rule(value, days, new_start):
    """A repeat rule for a series moved by `days`: its weekdays, and its day of the month, moved with it."""
    rule = [p.split("=", 1) for p in value.split(";") if "=" in p]
    daily = dict(rule).get("FREQ") == "DAILY"  # Its weekdays are which days it's on, not its own: they stay
    for part in rule:
        if part[0] == "BYDAY" and days % 7 and not daily:
            part[1] = ",".join(re.sub(r"(MO|TU|WE|TH|FR|SA|SU)$", lambda m: WEEKDAYS[(WEEKDAYS.index(m.group(1)) + days) % 7], d)
                               for d in part[1].split(","))
        elif part[0] == "BYMONTHDAY" and days and part[1].isdigit():
            part[1] = str(new_start.day)
        elif part[0] == "BYMONTH" and days and part[1].isdigit() and any(p[0] == "BYMONTHDAY" for p in rule):
            part[1] = str(new_start.month)
    return ";".join(f"{k}={v}" for k, v in rule)


def update_event(text, event):
    """The calendar file with its event changed (see `update` above). The rest (notes, alarms, who's invited…) stays."""
    items = split_events(text)
    blocks = [b for b in items if isinstance(b, list)]
    start, end = new_times(event)
    if not event.get("repeats"):
        rule = rule_line(event.get("repeat")) if "repeat" in event else None
        return join_events([with_alarm(replace(b, dropped(event) | TIMES | {"RRULE"}, naming(b, event) + time_lines(event) + ([rule] if rule else [])), event)
                            if isinstance(b, list) else b for b in items])
    master = master_of(items)
    if event.get("scope") == "one":
        rid = event.get("recurrence") or ""
        if not rid:
            raise Problem("Couldn't tell which day this is. Sync and try again")
        mine = next((b for b in blocks if recurrence_of(b) == rid), None)
        if mine is not None:  # Changed on its own before: changed again
            new = with_alarm(replace(mine, dropped(event) | TIMES, naming(mine, event) + time_lines(event)), event)
        else:  # A copy of the series, for that day: its own times, the day it was meant to be named
            first = get(master, "DTSTART")
            new = with_alarm(replace(master, dropped(event) | TIMES | {"RRULE", "RDATE", "EXDATE", "EXRULE"},
                          naming(master, event) + time_lines(event) + [time_line("RECURRENCE-ID", from_canon(rid), *first)]), event)
            return join_events(items[:items.index(master) + 1] + [new] + items[items.index(master) + 1:])
        return join_events([new if b is mine else b for b in items])
    # Every repeat: the series moved by as much as the one you changed, and as long as it now is
    orig = event.get("origStart")
    if orig is None:
        raise Problem("Couldn't tell which day this is. Sync and try again")
    was = date.fromisoformat(orig) if isinstance(orig, str) else datetime.fromtimestamp(orig / 1000, UTC).astimezone()
    if isinstance(was, datetime) != isinstance(start, datetime):
        raise Problem("A repeating event can't change between all day and times")
    delta, length = start - was, end - start
    first = get(master, "DTSTART")
    old_start = parse_time(first[1], first[0])[0]
    moved = old_start + delta
    days = ((moved.date() if isinstance(moved, datetime) else moved) - (old_start.date() if isinstance(old_start, datetime) else old_start)).days
    lines = naming(master, event) + [time_line("DTSTART", moved, *first), time_line("DTEND", moved + length, *first)]
    new_rule = rule_line(event["repeat"]) if "repeat" in event else None
    stopped = "repeat" in event and new_rule is None  # It's to stop repeating: the days changed on their own go too
    if new_rule:
        lines.append(new_rule)
    for _, name, params, value in own_lines(master):
        if name == "RRULE" and "repeat" not in event:
            lines.append(f"RRULE:{shift_rule(value, days, moved)}")
        elif name == "EXDATE" and not stopped:  # Days skipped: skipped where they've moved to
            values = [time_line("EXDATE", parse_time(v, params)[0] + delta, params, v) for v in value.split(",")]
            lines.extend(values)
    new_master = with_alarm(replace(master, dropped(event) | TIMES | {"RRULE", "EXDATE"}, lines), event)
    # A day changed on its own: the day it's meant to be, moved; its own name and where kept, unless the series' changed
    renamed = event["title"].strip() != unescape((get(master, "SUMMARY") or ({}, ""))[1])
    replaced = event.get("place", "").strip() != unescape((get(master, "LOCATION") or ({}, ""))[1])
    out = []
    for b in items:
        if b is master:
            b = new_master
        elif isinstance(b, list) and stopped:
            continue
        elif isinstance(b, list):
            rid = get(b, "RECURRENCE-ID")
            own = {"title": event["title"] if renamed else unescape((get(b, "SUMMARY") or ({}, ""))[1]),
                   "place": event.get("place", "") if replaced else unescape((get(b, "LOCATION") or ({}, ""))[1])}
            b = with_alarm(replace(b, NAMING | {"RECURRENCE-ID"}, naming(b, own) + [time_line("RECURRENCE-ID", parse_time(rid[1], rid[0])[0] + delta, *rid)]), event)
        out.append(b)
    return join_events(out)


def skip_day(text, event):
    """The calendar file with one day of a repeating event skipped (and that day's own changes, if it had any, gone)."""
    items = split_events(text)
    master = master_of(items)
    rid = event.get("recurrence") or ""
    if not rid:
        raise Problem("Couldn't tell which day this is. Sync and try again")
    first = get(master, "DTSTART")
    skipped = replace(master, {"DTSTAMP"}, [f"DTSTAMP:{stamp()}", time_line("EXDATE", from_canon(rid), *first)])
    return join_events([skipped if b is master else b for b in items if not (isinstance(b, list) and recurrence_of(b) == rid)])


def main(args):
    if len(args) == 3 and args[0] == "events":
        start, end = date.fromisoformat(args[1]), date.fromisoformat(args[2])
        server = Server(*credentials())
        calendars = server.find_calendars()
        if not calendars:
            raise Problem("No calendars at that address")
        events = []
        for c in calendars:
            for e in server.events(c["href"], start, end):
                e["calendar"] = c["href"]
                events.append(e)
        return {"ok": True, "calendars": calendars, "events": events}
    if len(args) == 2 and args[0] == "add":
        event = json.loads(sys.stdin.read())
        if not str(event.get("title", "")).strip():
            raise Problem("The event needs a name")
        server = Server(*credentials())
        uid = event.get("uid") or f"{uuid.uuid4()}@ninomae"
        href = args[1] if args[1].endswith("/") else args[1] + "/"
        try:
            server.request("PUT", urllib.parse.urljoin(href, uid + ".ics"), build_event(event, uid),
                           {"Content-Type": "text/calendar; charset=utf-8", "If-None-Match": "*"})
        except Problem as p:
            if p.status != 412:
                raise  # Already there: sent before, its answer lost on the way back
        return {"ok": True, "uid": uid, "etag": server.etag}
    if len(args) == 1 and args[0] in ("update", "delete"):
        event = json.loads(sys.stdin.read())
        server = Server(*credentials())
        etag = {"If-Match": event["etag"]} if event.get("etag") else {}
        if args[0] == "delete" and not (event.get("repeats") and event.get("scope") == "one"):
            server.request("DELETE", event["href"], headers=etag)  # Gone already (404): what was asked
            return {"ok": True, "etag": ""}
        if args[0] == "update" and not str(event.get("title", "")).strip():
            raise Problem("The event needs a name")
        status, text = server.request("GET", event["href"])
        if status != 200:
            raise Problem("Nothing at that address. Check the path")
        change = update_event if args[0] == "update" else skip_day
        server.request("PUT", event["href"], change(text.decode("utf-8", "replace"), event),
                       {"Content-Type": "text/calendar; charset=utf-8", **etag})
        return {"ok": True, "etag": server.etag}
    if len(args) == 1 and args[0] == "rule":
        event = json.loads(sys.stdin.read())
        status, text = Server(*credentials()).request("GET", event["href"])
        if status != 200:
            raise Problem("Nothing at that address. Check the path")
        return {"ok": True, "repeat": rule_of(text.decode("utf-8", "replace"))}
    if len(args) == 2 and args[0] == "search":
        words = args[1].casefold().split()
        today = date.today()
        server = Server(*credentials())
        found = []
        for c in server.find_calendars():
            for e in server.events(c["href"], today - timedelta(days=365), today + timedelta(days=366)):
                text = " ".join((e.get("title", ""), e.get("place", ""), e.get("notes", ""))).casefold()
                if all(w in text for w in words):
                    e["calendar"] = c["href"]
                    found.append(e)
        key = lambda e: e["start"] if isinstance(e["start"], str) else datetime.fromtimestamp(e["start"] / 1000).date().isoformat()
        return {"ok": True, "events": sorted(found, key=key)}
    raise Problem("Usage: caldav.py events START END | add HREF | update | delete | rule | search TEXT")


if __name__ == "__main__":
    try:
        result = main(sys.argv[1:])
    except Problem as p:
        result = {"ok": False, "error": str(p), **({"offline": True} if p.offline else {})}
    except Exception as e:  # noqa: BLE001  Anything unexpected: still one line the window can show
        result = {"ok": False, "error": f"{type(e).__name__}: {e}"}
    print(json.dumps(result))
