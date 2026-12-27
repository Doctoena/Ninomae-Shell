#!/usr/bin/env bash
# Opens Ninomae Settings, optionally on a page by name (open-settings.sh keybinds, bar, power…), and on one option of
# it, by its name and its section's (open-settings.sh appearance "Glass panels" "Theme").
# If it's already open, that window comes forward and switches page instead: a second `qs -p`
# instance would just exit (qs refuses duplicates), so the launch looked like it did nothing.
settings="$(realpath "$(dirname "$(realpath "$0")")/../settings.qml")" # Normalised: qs finds instances by path
page="${1:-}" option="${2:-}" section="${3:-}"
[[ -n $option ]] && qs -p "$settings" ipc call settings option "$page" "$option" "$section" >/dev/null 2>&1 && exit 0
qs -p "$settings" ipc call settings open "$page" >/dev/null 2>&1 && exit 0

# On a tall screen (1400 px and up, as a 1440 px ultrawide), everything in it a size up, so it reads as on a 1080p one
# from further away. The focused screen's height as windows see it: after its scale, and turned with it
height="$(hyprctl monitors -j 2>/dev/null | jq -r 'first(.[] | select(.focused)) | (if .transform % 2 == 1 then .width else .height end) / .scale' 2>/dev/null)"
if [[ "${height%.*}" =~ ^[0-9]+$ ]] && (( ${height%.*} >= 1400 )); then
    export QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-1.15}" # Unless one is set already
fi
NINOMAE_SETTINGS_PAGE="$page" NINOMAE_SETTINGS_OPTION="$option" NINOMAE_SETTINGS_SECTION="$section" exec qs -p "$settings"
