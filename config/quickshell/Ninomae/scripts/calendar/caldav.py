#!/usr/bin/env python3
"""The calendar window's link to your CalDAV server (Radicale, Nextcloud, iCloud…), standard library only.

The address, username and password are read from the keyring (Settings → Calendar keeps them there, under
"calendar"), so they never pass through the command line. NINOMAE_CALDAV_URL (_USER, _PASSWORD) use another server.

    caldav.py events START END   your calendars, and their events from START to END (YYYY-MM-DD, END not included)
    caldav.py add HREF           adds the event read from stdin as JSON to the calendar at HREF:
                                 {"title", "place", "allDay", "start", "end"}: all day, dates (YYYY-MM-DD, end not
                                 included), else times in ms since 1970

Prints one line of JSON: {"ok": true, …} or {"ok": false, "error": "what went wrong, for the window"}.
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
    """Something to tell the user, as it's worded."""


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
                    raise Problem(f"{parts.hostname} closed the connection ({e})") from None
            except TimeoutError:
                raise Problem(f"{parts.hostname} didn't answer in time") from None
            except OSError as e:  # Not found, refused, no network, a certificate it can't trust…
                self.conn = None
                raise Problem(f"Can't reach {parts.netloc}: {getattr(e, 'strerror', None) or e}") from None
        if res.status in (301, 302, 307, 308) and redirects > 0 and res.getheader("Location"):
            return self.request(method, urllib.parse.urljoin(url, res.getheader("Location")), body, headers, redirects - 1)
        if res.status == 401:
            raise Problem("Wrong username or password")
        if res.status == 403:
            text = content[:200].decode(errors="replace")
            if "error code: 10" in text:  # Cloudflare's own refusals (1010, 1020…): its firewall, not the server
                raise Problem(f"Cloudflare blocked it ({text.strip()})")
            raise Problem("The server didn't allow that")
        if res.status == 404:
            raise Problem("Nothing at that address. Check the path")
        if res.status >= 400:
            raise Problem(f"The server said {res.status} {res.reason}")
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
        """The calendars at the address: it can be one calendar (one request), your calendars' folder, or the
        server's root (it's asked where yours are)."""
        root = self.xml("PROPFIND", self.url, self.PROPS, 0)
        if root.find(".//d:resourcetype/c:calendar", NS) is not None:
            return self.calendars_in(root, self.url)
        home = root.find(".//c:calendar-home-set/d:href", NS)
        if home is None:
            principal = root.find(".//d:current-user-principal/d:href", NS)
            if principal is not None:
                found = self.xml("PROPFIND", urllib.parse.urljoin(self.url, principal.text.strip()), self.PROPS, 0)
                home = found.find(".//c:calendar-home-set/d:href", NS)
        home_url = urllib.parse.urljoin(self.url, home.text.strip()) if home is not None else self.url
        return self.calendars_in(self.xml("PROPFIND", home_url, self.PROPS, 1), home_url)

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
            <d:prop><c:calendar-data><c:expand start="{s}" end="{e}"/></c:calendar-data></d:prop>
            <c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">
            <c:time-range start="{s}" end="{e}"/></c:comp-filter></c:comp-filter></c:filter></c:calendar-query>"""
        root = self.xml("REPORT", href, query, 1)
        out = []
        for data in root.iter("{urn:ietf:params:xml:ns:caldav}calendar-data"):
            for event in parse_events(data.text or ""):
                out.extend(occurrences(event, start, end))
        return out


# ── iCalendar ──

def unfold(text):
    return re.sub(r"\r?\n[ \t]", "", text).splitlines()


def unescape(value):
    return re.sub(r"\\(.)", lambda m: "\n" if m.group(1) in "nN" else m.group(1), value)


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
                depth += 1  # An alarm inside the event: its lines aren't the event's
            continue
        if name == "END":
            if value.upper() == "VEVENT" and current is not None:
                if "start" in current:
                    events.append(current)
                current = None
            elif current is not None:
                depth -= 1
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
            if freq == "DAILY":
                batch = [first + timedelta(days=step * every)]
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
            if not batch and step > 0:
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
        finish = t + length
        if event["allDay"]:
            if finish <= start or t >= end:
                continue
            out.append({"allDay": True, "start": t.isoformat(), "end": finish.isoformat()})
        else:
            if finish.date() < start or t.date() >= end:
                continue
            out.append({"allDay": False, "start": int(t.timestamp() * 1000), "end": int(finish.timestamp() * 1000)})
        out[-1].update(title=event.get("title", "(No title)"), place=event.get("place", ""), notes=event.get("notes", "")[:2000],
                       uid=event.get("uid", ""))
    return out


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


def build_event(event, uid):
    stamp = datetime.now(UTC).strftime("%Y%m%dT%H%M%SZ")
    if event.get("allDay"):
        s = date.fromisoformat(event["start"])
        e = date.fromisoformat(event.get("end") or "") if event.get("end") else s + timedelta(days=1)
        times = [f"DTSTART;VALUE=DATE:{s:%Y%m%d}", f"DTEND;VALUE=DATE:{max(e, s + timedelta(days=1)):%Y%m%d}"]
    else:
        utc = lambda ms: datetime.fromtimestamp(ms / 1000, UTC).strftime("%Y%m%dT%H%M%SZ")
        times = [f"DTSTART:{utc(event['start'])}", f"DTEND:{utc(max(event['end'], event['start']))}"]
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Ninomae//Calendar//EN", "BEGIN:VEVENT",
             f"UID:{uid}", f"DTSTAMP:{stamp}", *times, f"SUMMARY:{escape(event['title'].strip())}"]
    if event.get("place", "").strip():
        lines.append(f"LOCATION:{escape(event['place'].strip())}")
    lines += ["END:VEVENT", "END:VCALENDAR"]
    return "\r\n".join(fold(line) for line in lines) + "\r\n"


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
        uid = f"{uuid.uuid4()}@ninomae"
        href = args[1] if args[1].endswith("/") else args[1] + "/"
        server.request("PUT", urllib.parse.urljoin(href, uid + ".ics"), build_event(event, uid),
                       {"Content-Type": "text/calendar; charset=utf-8", "If-None-Match": "*"})
        return {"ok": True, "uid": uid}
    raise Problem("Usage: caldav.py events START END | add HREF")


if __name__ == "__main__":
    try:
        result = main(sys.argv[1:])
    except Problem as p:
        result = {"ok": False, "error": str(p)}
    except Exception as e:  # noqa: BLE001  Anything unexpected: still one line the window can show
        result = {"ok": False, "error": f"{type(e).__name__}: {e}"}
    print(json.dumps(result))
