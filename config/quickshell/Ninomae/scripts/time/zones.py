#!/usr/bin/env python3
"""The time zones to pick from in Settings (modules/settings/TimeSection.qml), as JSON:

{"now": "America/Edmonton", "zones": [{"id", "city", "country", "code", "minutes"}]}

`minutes` is how far it is from UTC today. In the time zone database's order: a country's main cities come first.
"""
import json
import os
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

DATABASE = Path("/usr/share/zoneinfo")


def rows(name):
    for line in (DATABASE / name).read_text().splitlines():
        if line and not line.startswith("#"):
            yield line.split("\t")


def current():
    """Where /etc/localtime points. Without one the PC is on UTC"""
    try:
        return os.path.normpath(os.readlink("/etc/localtime")).split("zoneinfo/", 1)[1]
    except (OSError, IndexError):
        return "UTC"


def zone(zone_id, code="", country=""):
    try:
        minutes = int(datetime.now(ZoneInfo(zone_id)).utcoffset().total_seconds() // 60)
    except (ZoneInfoNotFoundError, ValueError):
        return None
    return {"id": zone_id, "city": zone_id.split("/")[-1].replace("_", " "), "country": country, "code": code, "minutes": minutes}


def main():
    countries = {code: name for code, name, *_ in rows("iso3166.tab")}
    now = current()
    zones = [zone(zone_id, code, countries.get(code, "")) for code, _, zone_id, *_ in rows("zone.tab")]
    for extra in dict.fromkeys(["UTC", now]): # One that isn't a place, or an older name for one
        if not any(z and z["id"] == extra for z in zones):
            zones.append(zone(extra))
    print(json.dumps({"now": now, "zones": [z for z in zones if z]}))


main()
