# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# What the components share: the checklist, paths, the links and each machine's own files

QS_CONFIG="Ninomae"
GENERATED="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated" # What the wallpaper colours make
VENV="$HOME/.local/state/quickshell/.venv"
STEAM_PLUGIN_ID="me.tysmith.steam-native-notifications"
STEAM_PLUGIN="${XDG_DATA_HOME:-$HOME/.local/share}/millennium/plugins/$STEAM_PLUGIN_ID.star"
STEAM_THEME="$HOME/.local/share/Steam/millennium/themes/Material-Theme"
NINOMAE_PLUGIN="${XDG_DATA_HOME:-$HOME/.local/share}/millennium/plugins/ninomae"
STEAM_CONTROL="$DOTFILES/config/quickshell/Ninomae/scripts/game-launcher/steam_control.py"

# home path (relative to $HOME)  →  path inside this repo
LINKS=(
    ".config/hypr|config/hypr"
    ".config/quickshell|config/quickshell"
    ".config/ninomae-shell|config/ninomae-shell"
    ".config/matugen|config/matugen"
    ".config/kitty|config/kitty"
    ".config/fish|config/fish"
    ".config/fastfetch|config/fastfetch"
    ".config/lsd|config/lsd"
    ".config/btop|config/btop"
    ".config/fuzzel|config/fuzzel"
    ".config/qt6ct|config/qt6ct"
    ".config/Kvantum|config/Kvantum"
    ".config/gtk-3.0|config/gtk-3.0"
    ".config/gtk-4.0|config/gtk-4.0"
    ".config/xdg-desktop-portal|config/xdg-desktop-portal"
    ".config/systemd/user/hyprland-session.target|config/systemd/user/hyprland-session.target" # Lets the portal start (Fedora 44+)
    ".icons|assets/icons"
    ".local/share/icons/Ninomae-Icons-purple|assets/icons/Ninomae-Icons-purple" # KDE/Qt icon lookup skips ~/.icons
    ".local/share/fonts|assets/fonts"
    "Pictures/Wallpapers|assets/wallpapers"
)

# Each machine's own copy of a file the repo ships a default for: "yours|default". Made once from the default,
# then git ignores it: the shell's settings, and configs the apps rewrite themselves (so a change in btop or
# Kvantum Manager never shows up in git, or stops `ninomae update` from pulling)
LOCAL_COPIES=(
    "config/ninomae-shell/config.json|config/ninomae-shell/config.default.json"
    "config/btop/btop.conf|config/btop/btop.default.conf"
    "config/qt6ct/qt6ct.conf|config/qt6ct/qt6ct.default.conf"
    "config/Kvantum/kvantum.kvconfig|config/Kvantum/kvantum.default.kvconfig"
    "config/gtk-3.0/settings.ini|config/gtk-3.0/settings.default.ini"
    "config/gtk-4.0/settings.ini|config/gtk-4.0/settings.default.ini"
    "config/hypr/hyprland/keyboard.lua|config/hypr/hyprland/keyboard.default.lua"
    "config/hypr/hypridle.conf|config/hypr/hypridle.default.conf"
)
# Yours, but in git once: kept across the pull that stops tracking them (the LOCAL_COPIES too)
KEEP_ACROSS_PULL=(config/gtk-3.0/bookmarks)

# The checklist: "label|key|on-by-default". Labels mustn't contain commas
COMPONENTS=(
    "Packages and repositories — Hyprland · the shell · apps (needs sudo)|packages|on"
    "Multimedia codecs — RPM Fusion · full ffmpeg · video drivers (needs sudo)|codecs|on"
    "Configs — linked into ~/.config · fonts · icons · wallpapers|configs|on"
    "Shell extras — Python helpers · gooey drawer plugin · wallpaper colours|shell|on"
    "App themes — VS Code · Zen · Discord (the ones installed)|apps|on"
    "Steam — Material theme · notifications · the launcher's download controls|steam|on"
    "YouTube Music — the Pear Desktop app · themed with your wallpaper (needs sudo)|music|off"
    "Login screen — SDDM theme (needs sudo)|sddm|on"
    "Boot splash — Plymouth theme · rebuilds the boot image (needs sudo)|boot|off"
    "fish as your login shell (needs sudo)|fish|on"
)
COMPONENT_KEYS=() # The keys above, in order
for c in "${COMPONENTS[@]}"; do c=${c#*|}; COMPONENT_KEYS+=("${c%%|*}"); done
component_label() { local c; for c in "${COMPONENTS[@]}"; do [[ $c == *"|$1|"* ]] && { echo "${c%%|*}"; return; }; done; }
has_pkg() { rpm -q "$1" >/dev/null 2>&1; }
component_name() { local l; l=$(component_label "$1"); l=${l%% — *}; case $1 in packages) l=Packages ;; codecs) l=Codecs ;; fish) l="fish shell" ;; esac; echo "$l"; }
component_needs_sudo() { [[ $(component_label "$1") == *"(needs sudo)"* ]]; }
