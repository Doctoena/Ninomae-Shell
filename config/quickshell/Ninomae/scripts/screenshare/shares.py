#!/usr/bin/env python3
"""Who's capturing the screen, for the bar's screen-share capsule (services/ScreenShare.qml).

A share goes through the screen-sharing portal (xdg-desktop-portal-hyprland), which gives the picture to PipeWire as
a Video/Source node; the app sharing it (Discord, OBS, a browser call) reads it through a stream node of its own, linked
to it. Hyprland's screencast events say a share started, but not reliably when it ended (one said "stopped" half a
second into a capture that went on), so this is what says what's sharing now.

  shares.py list        JSON: [{"node", "app", "binary", "class", "pid"}], one for each app reading a portal node
  shares.py stop NODE   Ends that share: the portal's node goes, and the app sees its stream end

The shell's own clip recorder (gpu-screen-recorder, through the same portal while a game runs) isn't listed.
"""
import json
import os
import subprocess
import sys

OWN = {"gpu-screen-recorder"}  # The clip recorder: not something sharing your screen


def props(obj):
    return (obj.get("info") or {}).get("props") or {}


def parent_pid(pid):
    try:
        with open(f"/proc/{pid}/stat") as f:
            # The name (2nd field) can hold spaces and brackets: the ppid comes after its last ")"
            return int(f.read().rsplit(")", 1)[1].split()[1])
    except (OSError, IndexError, ValueError):
        return 0


def window_classes():
    """{pid: class} of every window: an Electron app's capture runs in a child of its window's process"""
    try:
        out = subprocess.run(["hyprctl", "clients", "-j"], check=False, capture_output=True, text=True, timeout=3).stdout
        return {c["pid"]: c.get("class", "") for c in json.loads(out or "[]")}
    except (OSError, subprocess.SubprocessError, ValueError):
        return {}


def window_class(pid, classes):
    seen = 0
    while pid > 1 and seen < 16:
        if pid in classes:
            return classes[pid]
        pid = parent_pid(pid)
        seen += 1
    return ""


def shares():
    try:
        out = subprocess.run(["pw-dump"], check=False, capture_output=True, text=True, timeout=5).stdout
        objects = json.loads(out or "[]")
    except (OSError, subprocess.SubprocessError, ValueError):
        return []
    by_id = {o.get("id"): o for o in objects}
    sources = {o["id"] for o in objects if o.get("type") == "PipeWire:Interface:Node"
               and props(o).get("node.name") == "xdg-desktop-portal-hyprland"
               and props(o).get("media.class") == "Video/Source"}
    if not sources:
        return []
    readers = set()
    for o in objects:
        if o.get("type") != "PipeWire:Interface:Link":
            continue
        info = o.get("info") or {}
        if info.get("output-node-id") in sources:
            readers.add((info["output-node-id"], info.get("input-node-id")))
    classes = None
    found = []
    for source, reader in sorted(readers):
        client = by_id.get(int(props(by_id.get(reader, {})).get("client.id", -1)), {})
        cp = props(client)
        binary = cp.get("application.process.binary", "")
        if binary in OWN:
            continue
        try:
            pid = int(cp.get("application.process.id", 0))
        except ValueError:
            pid = 0
        if classes is None:
            classes = window_classes()
        entry = {"node": source, "app": cp.get("application.name", "") or binary, "binary": binary,
                 "class": window_class(pid, classes) if pid else "", "pid": pid}
        if entry not in found:
            found.append(entry)
    return found


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "list":
        print(json.dumps(shares()))
    elif len(sys.argv) >= 3 and sys.argv[1] == "stop" and sys.argv[2].isdigit():
        node = int(sys.argv[2])
        if any(s["node"] == node for s in shares()):  # Only a portal node that's being read: never anything else
            subprocess.run(["pw-cli", "destroy", str(node)], check=False, capture_output=True, timeout=5)
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    os.environ.setdefault("LC_ALL", "C.UTF-8")
    main()
