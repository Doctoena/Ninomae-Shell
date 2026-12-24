#!/usr/bin/env bash
# Copies the Ninomae Zen theme into every Zen profile (Flatpak and native), and keeps the live theme
# extension's colours current. Copies rather than symlinks because the Flatpak can't read ~/Ninomae-Shell.
# Run by matugen after it regenerates colours.
#
# Zen only reads userChrome.css at startup, so the colours also go to the Ninomae live theme extension
# (live-theme/), which sets them as the browser theme while Zen runs. It's loaded unpacked from a
# folder Zen can see (a proxy file in each profile points at it), so rewriting its colors.json there
# is all a colour change takes. Zen asks once, at its next start, whether to enable it.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/chrome"
EXT_ID="ninomae-live-theme@ninomae"

# Glass (Settings → Appearance → Glass panels): the shell passes it as NINOMAE_GLASS=1/0 when it changes
# (services/GlassBlur.qml), before config.json may be saved; otherwise (matugen) it's read from there, on
# by default like the setting
glass_on() {
    case "${NINOMAE_GLASS:-}" in 1) return 0 ;; 0) return 1 ;; esac
    python3 -c '
import json, os, sys
try:
    on = json.load(open(os.path.expanduser("~/.config/ninomae-shell/config.json"))).get("appearance", {}).get("glass", True)
except (OSError, ValueError):
    on = True
sys.exit(0 if on else 1)'
}
# The palette as JSON for the extension: {"bg": "#14121c", "surface-2": …} from ninomae-colors.css, plus
# "window": the colour behind the toolbar and tabs, 94 % with glass on like the other windows (Hyprland
# blurs behind it), solid with it off
colors_json() {
    local alpha=""
    glass_on && alpha="f0"
    sed -n 's/^ *--nino-\([a-z0-9-]*\): *\(#[0-9a-fA-F]\{6\}\);.*/"\1": "\2"/p' "$SRC/ninomae-colors.css" |
        sed "s/^\"bg\": \"\\(#[0-9a-fA-F]*\\)\"\$/&\n\"window\": \"\\1$alpha\"/" |
        paste -sd, | sed 's/^/{/; s/$/}/'
}
# Adds a pref to a profile's user.js unless it already sets it
add_pref() {
    grep -qs "\"$2\"" "$1/user.js" || echo "user_pref(\"$2\", $3);" >> "$1/user.js"
}

for root in "$HOME/.var/app/app.zen_browser.zen/.zen" "$HOME/.zen"; do
    [ -f "$root/profiles.ini" ] || continue
    # The extension's folder, next to the profiles (for the Flatpak, inside the folder it can see)
    ext="$root/ninomae-live-theme"
    mkdir -p "$ext"
    cp -f "$HERE/live-theme/manifest.json" "$HERE/live-theme/background.js" "$ext/"
    # Left from the website styles (removed): the add-on's button, its page script and the site sheets
    rm -rf "$ext/sites" "$ext/sites.json" "$ext/page.js" "$ext/popup.html" "$ext/popup.css" "$ext/popup.js" \
        "$ext/icon.svg" "$ext/check.svg"
    if [ -f "$SRC/ninomae-colors.css" ]; then
        colors_json > "$ext/colors.json.tmp"
        mv -f "$ext/colors.json.tmp" "$ext/colors.json" # Whole, never half-written
    fi
    while IFS= read -r rel; do
        prof="$root/$rel"
        [ -d "$prof" ] || continue
        mkdir -p "$prof/chrome" "$prof/extensions"
        cp -f "$SRC/userChrome.css" "$SRC/userContent.css" "$prof/chrome/"
        [ -f "$SRC/ninomae-colors.css" ] && cp -f "$SRC/ninomae-colors.css" "$prof/chrome/"
        # Proxy file: the extension is loaded from the folder it names
        printf '%s\n' "$ext" > "$prof/extensions/$EXT_ID"
        # userChrome.css is only read with this on
        add_pref "$prof" toolkit.legacyUserProfileCustomizations.stylesheets true
        # The live theme extension isn't signed; Zen allows that with this off
        add_pref "$prof" xpinstall.signatures.required false
        # Zen ignores browser themes (the extension's included) unless this is off
        add_pref "$prof" zen.theme.disable-lightweight false
        # A see-through window, like the other windows: userChrome.css keeps the web page solid
        add_pref "$prof" zen.widget.linux.transparency true
    done < <(sed -n 's/^Path=//p' "$root/profiles.ini")
done
