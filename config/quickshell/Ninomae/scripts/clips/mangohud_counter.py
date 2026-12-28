#!/usr/bin/env python3
"""Shows or hides MangoHud's own counter, for the frame rate pinned from the in-game overlay to stand in for it.

  mangohud_counter.py show|hide

MangoHud reads its config again whenever that changes, so this works while a game runs. Hidden is see-through:
its no_display would end the frame-rate log too, which the overlay's figures come from. Written to MangoHud.conf
(matugen's, or your own: only the lines under MARK are ever added or taken out) and to a file for each of the
layouts the launcher offers, which it makes when missing (LaunchOptionsPanel points a game at one with
MANGOHUD_CONFIGFILE). Files that are right already aren't touched: a change starts a new log.
"""
import os
import sys

FOLDER = os.path.expanduser("~/.config/MangoHud")
MARK = "# Hidden by Ninomae while the frame rate is pinned on the game"
HIDDEN = f"\n{MARK}\nalpha=0\nbackground_alpha=0\n"
# The log as MangoHud.conf's, into the folder GameOverlay reads
PRESET = """# MangoHud's layout {0}, for the launcher's Launch options. Made by Ninomae (mangohud_counter.py)
preset={0}
output_folder=~/.cache/quickshell/mangohud
autostart_log=1
log_interval=250
"""


def update(path, hide, fallback=None):
    try:
        with open(path) as f:
            old = f.read()
    except FileNotFoundError:
        old = None
        if fallback is None:
            return
    shown = (fallback if old is None else old).replace(HIDDEN, "")
    new = shown + HIDDEN if hide else shown
    if new == old:
        return
    # In place, in one go: MangoHud watches this very file
    with open(path, "r+" if old is not None else "w") as f:
        f.write(new)
        f.truncate()


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("show", "hide"):
        sys.exit(__doc__)
    hide = sys.argv[1] == "hide"
    os.makedirs(FOLDER, exist_ok=True)
    update(os.path.join(FOLDER, "MangoHud.conf"), hide)
    for preset in range(1, 5):
        update(os.path.join(FOLDER, f"ninomae-layout-{preset}.conf"), hide, PRESET.format(preset))


if __name__ == "__main__":
    main()
