#!/usr/bin/env python3
"""The screen-sharing portal's window picker (xdg-desktop-portal-hyprland's custom_picker_binary, in hypr/xdph.conf).

The clip recorder records just the game's window: before it starts, the shell leaves a note with that window's
address ($XDG_RUNTIME_DIR/ninomae-clip-window, "<address> <unix time>"). A request within a few seconds of it gets
that window, with no dialog, and the note is used up. Any other request (Discord, a browser sharing a screen) gets
Hyprland's own picker, as without this.

The portal gives the windows in $XDPH_WINDOW_SHARING_LIST, each "<id>[HC>]<class>[HT>]<title>[HE>]<address>[HA>]",
and reads the answer from stdout: "[SELECTION]/window:<id>".
"""
import os
import re
import sys
import time

NOTE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "ninomae-clip-window")
FRESH = 15  # Seconds: the recorder asks at once, so an older note is from one that never asked


def chosen():
    """The id of the game's window, if the clip recorder asked just now"""
    try:
        with open(NOTE) as f:
            note = f.read().split()
        os.remove(NOTE)  # One request only
        address, written = note
    except (OSError, ValueError):
        return None
    if time.time() - float(written) > FRESH:
        return None
    want = int(address, 16)
    for entry in os.environ.get("XDPH_WINDOW_SHARING_LIST", "").split("[HA>]"):
        m = re.match(r"(\d+)\[HC>\].*\[HE>\](\w+)$", entry, re.DOTALL)
        if m and int(m.group(2), 0) == want:
            return m.group(1)
    return None


def main():
    window = chosen()
    if window is not None:
        print(f"[SELECTION]/window:{window}", flush=True)
        return
    os.execvp("hyprland-share-picker", ["hyprland-share-picker", *sys.argv[1:]])


if __name__ == "__main__":
    main()
