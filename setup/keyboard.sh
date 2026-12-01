# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Keyboard layout

# ── Keyboard layout (config/hypr/hyprland/keyboard.lua: Hyprland and the login screen read it) ──
# A layout is "layout" or "layout:variant", as xkb names them: us, us:dvorak, de, fr:azerty…
KEYBOARD_LUA="$DOTFILES/config/hypr/hyprland/keyboard.lua"
XKB_RULES=/usr/share/X11/xkb/rules/evdev.lst
keyboard_field() { # keyboard_field FILE layout|variant
    sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$1" 2>/dev/null | head -n1
}
keyboard_join() { [[ -n $2 ]] && echo "$1:$2" || echo "$1"; }
keyboard_current() { # Yours if set, else this computer's (what Fedora's setup picked), else US
    if [[ -f $KEYBOARD_LUA ]]; then keyboard_join "$(keyboard_field "$KEYBOARD_LUA" layout)" "$(keyboard_field "$KEYBOARD_LUA" variant)"; return; fi
    local status layout variant
    status=$(localectl status 2>/dev/null)
    layout=$(sed -n 's/^ *X11 Layout: *//p' <<<"$status"); layout=${layout%%,*}
    variant=$(sed -n 's/^ *X11 Variant: *//p' <<<"$status"); variant=${variant%%,*}
    local kb; kb=$(keyboard_join "${layout:-us}" "$variant")
    keyboard_valid "$kb" && echo "$kb" || echo us
}
# xkb's name for a layout (and variant): us:dvorak → English (Dvorak). Fails when xkb doesn't know it
keyboard_lookup() {
    local layout=${1%%:*} variant=; [[ $1 == *:* ]] && variant=${1#*:}
    [[ $layout =~ ^[A-Za-z0-9_-]+$ && $variant =~ ^[A-Za-z0-9_-]*$ ]] || return 1
    [[ -r $XKB_RULES ]] || { echo "$1"; return 0; }
    awk -v l="$layout" -v v="$variant" '/^!/ { s = $2; next }
        (s == "layout" && $1 == l && v == "") || (s == "variant" && $1 == v && $2 == l ":") {
            sub(/^ *[^ ]+ +/, ""); if (v != "") sub(/^[^ ]+ +/, ""); print; found = 1; exit }
        END { exit !found }' "$XKB_RULES"
}
keyboard_valid() { keyboard_lookup "$1" >/dev/null; }
keyboard_name() { keyboard_lookup "$1" || echo "$1"; }
keyboard_set() { # keyboard_set us:dvorak (your copy made from the default first)
    local layout=${1%%:*} variant=; [[ $1 == *:* ]] && variant=${1#*:}
    [[ -f $KEYBOARD_LUA ]] || run cp "$DOTFILES/config/hypr/hyprland/keyboard.default.lua" "$KEYBOARD_LUA" || return 1
    run sed -i -e "s/^\([[:space:]]*layout[[:space:]]*=[[:space:]]*\)\"[^\"]*\"/\1\"$layout\"/" \
               -e "s/^\([[:space:]]*variant[[:space:]]*=[[:space:]]*\)\"[^\"]*\"/\1\"$variant\"/" "$KEYBOARD_LUA"
}
