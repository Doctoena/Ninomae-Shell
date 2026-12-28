#!/usr/bin/env python3
"""The control centre's Network page: what NetworkManager's D-Bus types in Quickshell don't cover.

wifi.py share        The Wi-Fi in use as a QR code a phone's camera joins from. Prints JSON: {ssid, password, rows}, a
                     row of the code being a string of 0s and 1s, or {error}: "none" (not on Wi-Fi), "company" (a login
                     of your own, not one password), "password" (it isn't saved here) or "library" (no libqrencode).
wifi.py find NAME    Looks for a network that hides its name: "open", "locked" (it has a password), "company" (a login
                     of your own) or "notfound".
wifi.py join NAME    Joins a network that hides its name, its password on stdin (an empty line: an open one). Prints
                     "ok", "notfound", "company", "password" (wrong, or it needs one) or "failed". It's looked for
                     first, so a mistyped name doesn't drop the network in use, and a try that fails leaves no
                     profile behind.
"""
import ctypes
import json
import os
import signal
import subprocess
import sys
import time
import uuid as uuids

SEARCH_SECONDS = 12


def nmcli(*args, text=None):
    return subprocess.run(["nmcli", *args], input=text, capture_output=True, text=True, check=False,
                          env={**os.environ, "LC_ALL": "C.UTF-8"})


def wifi_device():
    for line in nmcli("-t", "-f", "DEVICE,TYPE", "device").stdout.splitlines():
        name, _, kind = line.rpartition(":")
        if kind == "wifi":
            return name
    return ""


# ── Share ──

def setting(uuid, name):
    return nmcli("-s", "-e", "no", "-g", name, "connection", "show", uuid).stdout.removesuffix("\n")


def escaped(text):
    return "".join("\\" + c if c in '\\;,:"' else c for c in text)


def qr_rows(text):
    """The code's rows. Level H: what the mark in the middle covers can be worked out from the rest."""
    lib = ctypes.CDLL("libqrencode.so.4")

    class Code(ctypes.Structure):
        _fields_ = [("version", ctypes.c_int), ("width", ctypes.c_int), ("data", ctypes.POINTER(ctypes.c_ubyte))]

    lib.QRcode_encodeString.restype = ctypes.POINTER(Code)
    lib.QRcode_encodeString.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    code = lib.QRcode_encodeString(text.encode(), 0, 3, 2, 1)  # any size, level H, bytes, case kept
    if not code:
        raise OSError("too long for a code")
    width, data = code.contents.width, code.contents.data
    return ["".join(str(data[y * width + x] & 1) for x in range(width)) for y in range(width)]


def share():
    device = wifi_device()
    uuid = nmcli("-e", "no", "-g", "GENERAL.CON-UUID", "device", "show", device).stdout.strip() if device else ""
    if not uuid:
        return {"error": "none"}
    ssid = setting(uuid, "802-11-wireless.ssid")
    keys = setting(uuid, "802-11-wireless-security.key-mgmt")
    password, kind = "", "nopass"
    if keys in ("wpa-psk", "sae"):
        kind, password = "WPA", setting(uuid, "802-11-wireless-security.psk")
    elif keys == "none":
        kind, password = "WEP", setting(uuid, "802-11-wireless-security.wep-key0")
    elif keys not in ("", "owe"):
        return {"error": "company"}
    if kind != "nopass" and not password:
        return {"error": "password"}
    code = f"WIFI:T:{kind};S:{escaped(ssid)};"
    if password:
        code += f"P:{escaped(password)};"
    if setting(uuid, "802-11-wireless.hidden") == "yes":
        code += "H:true;"
    try:
        rows = qr_rows(code + ";")
    except OSError:
        return {"error": "library"}
    return {"ssid": ssid, "password": password, "rows": rows}


# ── Join ──

def find(device, ssid):
    """Its security as nmcli words it, or None. A hidden network only answers a search that names it, and
    NetworkManager turns one down right after another, so it keeps asking."""
    until = time.monotonic() + SEARCH_SECONDS
    pause = 0
    while True:
        for _ in range(4 if pause else 1):
            time.sleep(pause)
            pause = 0.5  # Straight after a find, it's still listed
            seen = nmcli("-t", "-e", "no", "-f", "SECURITY,SSID", "device", "wifi", "list", "ifname", device, "--rescan", "no")
            for line in seen.stdout.splitlines():
                security, _, name = line.partition(":")
                if name == ssid:
                    return security
        nmcli("device", "wifi", "rescan", "ifname", device, "ssid", ssid)
        if time.monotonic() > until:
            return None


def look(device, ssid):
    """What `find` prints, and the security it's from"""
    security = find(device, ssid) if device else None
    if security is None:
        return "notfound", ""
    return "company" if "802.1X" in security else "locked" if "WPA" in security or "WEP" in security else "open", security


def join(ssid, password):
    device = wifi_device()
    kind, security = look(device, ssid)
    if kind in ("notfound", "company"):
        return kind
    locked = kind == "locked"
    if locked and not password:
        return "password"
    keys = []
    if locked:
        only_wpa3 = "WPA3" in security and "WPA2" not in security and "WPA1" not in security
        keys = ["wifi-sec.key-mgmt", "sae" if only_wpa3 else "wpa-psk"] if "WPA" in security else ["wifi-sec.key-mgmt", "none"]
    uuid, joined = str(uuids.uuid4()), False  # Ours from the start, so whenever this stops it can be taken away
    try:
        added = nmcli("connection", "add", "type", "wifi", "con-name", ssid, "ifname", device, "autoconnect", "no",
                      "ssid", ssid, "wifi.hidden", "yes", "connection.uuid", uuid, *keys)
        if added.returncode != 0:
            return "failed"
        if locked:  # Over stdin: a command's words can be read by any program
            name = "psk" if "WPA" in security else "wep-key0"
            nmcli("connection", "edit", "uuid", uuid,
                  text=f"set 802-11-wireless-security.{name} {password}\nsave persistent\nquit\n")
            if not setting(uuid, f"802-11-wireless-security.{name}"):
                return "password"  # Not one it could be (too short)
        up = nmcli("--wait", "35", "connection", "up", "uuid", uuid, "ifname", device)
        if up.returncode != 0:
            return "password" if locked and "ecrets" in up.stderr else "failed"
        nmcli("connection", "modify", "uuid", uuid, "connection.autoconnect", "yes")
        joined = True
        return "ok"
    finally:
        if not joined:
            nmcli("connection", "delete", "uuid", uuid)


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))  # The card closed: tidy up on the way out
    if sys.argv[1:] == ["share"]:
        print(json.dumps(share()))
    elif len(sys.argv) == 3 and sys.argv[1] == "find":
        print(look(wifi_device(), sys.argv[2])[0])
    elif len(sys.argv) == 3 and sys.argv[1] == "join":
        print(join(sys.argv[2], sys.stdin.readline().rstrip("\n")))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
