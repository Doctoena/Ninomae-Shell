# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Packages and repositories

PACKAGES=(
    # Hyprland and its tools (COPR lionheartp/Hyprland, hypridle from Terra)
    hyprland hyprland-uwsm uwsm hyprland-guiutils hypridle hyprpicker hyprsunset
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-desktop-portal-gnome # gnome: Nautilus as the file picker
    # Quickshell (upstream 0.3+, COPR lionheartp/Hyprland) and its Qt runtime modules (qtimageformats: WebP
    # wallpapers, which the wallpaper picker accepts; without it they show blank)
    quickshell qt6-qtsvg qt6-qtpositioning qt6-qtwayland qt6-qtimageformats
    # Theming: wallpaper colours, GTK/Qt themes
    matugen adw-gtk3-theme qt6ct kvantum
    # Terminal, launcher, shell, and what the app keybinds open (Super+P files, Ctrl+Shift+Esc btop)
    kitty fuzzel fish lsd fastfetch nautilus btop
    # Steam and Vesktop (Discord with Vencord), both from Terra; themed in themes/steam and themes/discord
    steam vesktop
    # Gaming tools the game launcher's per-game "Launch options" can switch on
    gamemode mangohud gamescope
    # Gameplay clips (services/GameClips.qml): the replay recorder, from Terra; Qt Multimedia plays them in the
    # launcher's Clips page (ffmpeg-free, below, makes their thumbnails), and News videos, whose streams yt-dlp finds
    gpu-screen-recorder qt6-qtmultimedia yt-dlp
    # Clipboard, screenshots, input
    wl-clipboard cliphist grim slurp tesseract wtype
    # Audio, media, hardware (mpvpaper: video wallpapers, it brings mpv's library; nm-connection-editor and
    # blueman: the Wi-Fi and Bluetooth menus' Settings buttons; pipewire-utils: pw-play, the lightest player for
    # the shell's sounds, services/Audio.qml; easyeffects: the mic's noise suppression and the sound presets,
    # services/EasyEffects.qml, its gate, leveller and EQ from lsp-plugins-lv2)
    wireplumber pipewire-utils pavucontrol playerctl cava mpvpaper ffmpeg-free brightnessctl
    easyeffects lsp-plugins-lv2
    # (qrencode-libs: the QR code that shares your Wi-Fi, scripts/network/wifi.py)
    NetworkManager nm-connection-editor qrencode-libs bluez blueman upower power-profiles-daemon
    # Compressed swap in RAM, Fedora's default (removing the KDE group took it out once)
    zram-generator-defaults
    # Desktop services and helpers used by the shell (gnome-keyring-pam: login unlocks the keyring)
    gnome-keyring gnome-keyring-pam libsecret geoclue2 libnotify qalculate ImageMagick
    jq curl psmisc xdg-utils inotify-tools zenity
    # sqlite: the game launcher reads Lutris's games (pga.db) with its command line; without it they go undetected
    sqlite
    # Emoji (the shell's emoji picker, notifications, game news); without it they show as boxes
    google-noto-color-emoji-fonts
    # Login screen (sddm-wayland-plasma is swapped in below)
    sddm
    # Building the Ninomae.Blobs and Ninomae.Particles plugins (private-devel: Qt's GPU headers, for the
    # launcher's particles) and the shell's Python helpers
    git-core cmake ninja-build gcc-c++ qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel
    qt6-qtbase-private-devel
    python3
    # Settings → Keybinds names keys as your keyboard layout prints them (scripts/keyboard/xkb_layouts.py)
    xkbcomp
    # This installer's interface
    gum
)

# PACKAGES that aren't installed, one per line (one rpm call for all of them)
missing_packages() {
    rpm -q --qf '' "${PACKAGES[@]}" 2>/dev/null | sed -n 's/^package \(.*\) is not installed$/\1/p' |
        # RPM Fusion's full ffmpeg (the codecs component swaps it in) stands in for Fedora's ffmpeg-free
        { if has_pkg ffmpeg; then grep -vx 'ffmpeg-free'; else cat; fi; }
}

has_gpu() { # has_gpu VENDOR_ID: a display controller (PCI class 0x03xxxx) from that vendor is present
    local d
    for d in /sys/bus/pci/devices/*; do
        [[ $(<"$d/vendor") == "$1" && $(<"$d/class") == 0x03* ]] && return 0
    done 2>/dev/null
    return 1
}
# Fixes for hardware only some machines have; install and --update both run them
NV_MODULES_CONF=/etc/modules-load.d/nvidia-drm.conf
# NVIDIA (the laptop's hybrid RTX): load nvidia_drm at sysinit, well before SDDM. RPM Fusion keeps the
# driver out of the initramfs, so udev loads it late, and on some boots it's still initialising when the
# KWin greeter opens the GPU: both stall and the login screen never shows (a black-screen hang roughly
# every other boot). The desktop has no NVIDIA card, so it never raced.
need_nvidia_early() { has_gpu 0x10de && modinfo nvidia_drm >/dev/null 2>&1 && [[ ! -f $NV_MODULES_CONF ]]; }
# Intel iGPU firmware: without it i915 can't load its DMC firmware and turns off the GPU's runtime power
# management (battery drain on the laptop). Fedora doesn't always pull it in.
need_intel_firmware() { has_gpu 0x8086 && ! has_pkg intel-gpu-firmware; }
# Desktop monitors (the AMD desktop's ultrawide): no backlight, so brightness goes over the cable (DDC/CI)
# with ddcutil, which the shell's brightness keys and OSD use when it's there (services/Brightness.qml).
# Fedora's package loads i2c-dev and grants access itself. Laptops dim their own panel, so they skip it
need_ddcutil() { ! compgen -G "/sys/class/backlight/*" >/dev/null && ! has_pkg ddcutil; }
# Gameplay clips and the Clips page's trim encode H.264 on the GPU through VA-API. Without RPM Fusion
# (the codecs component, below, puts in the full drivers) Intel still gets Fedora's iHD driver here;
# AMD needs RPM Fusion's (Fedora's Mesa leaves H.264 encoding out)
repo_on() { # repo_on ID…: all of them are enabled
    local on id; on=$'\n'$(dnf repolist --enabled 2>/dev/null)
    for id; do [[ $on == *$'\n'"$id "* ]] || return 1; done
}
rpmfusion_free() { repo_on rpmfusion-free; }
need_intel_vaapi() { has_gpu 0x8086 && ! has_pkg libva-intel-media-driver && ! has_pkg intel-media-driver; }
hardware_fixes_pending() { need_nvidia_early || need_intel_firmware || need_ddcutil || need_intel_vaapi; }
# Older installs used noctalia's Quickshell fork (archived July 2026, no Qt 6.12 support). It owns
# /usr/bin/qs like upstream Quickshell does, so it's swapped rather than installed alongside
old_quickshell() { rpm -q --qf '%{NAME}\n' noctalia-qs-legacy noctalia-qs 2>/dev/null | grep -v 'not installed' | head -n1; }
swap_quickshell() {
    local old; old=$(old_quickshell)
    [[ -n $old ]] || return 0
    spin "Quickshell: $old → upstream quickshell" sudo dnf swap -y "$old" quickshell || return 1
    # The fork kept Qt's cache under its own name: bring over box art, cover art and notification
    # history (-n: never over anything the new build already wrote)
    local from="${XDG_CACHE_HOME:-$HOME/.cache}/noctalia-qs" to="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
    if [[ -d $from ]]; then
        run mkdir -p "$to"
        local d; for d in game-launcher media notifications; do
            [[ -d $from/$d ]] && run cp -rn "$from/$d" "$to/"
        done
        ok "Moved the shell's cache over (box art, cover art, notifications)"
    fi
}
hardware_fixes() {
    local failed=0
    if need_nvidia_early; then
        if printf 'nvidia_drm\n' | run sudo tee "$NV_MODULES_CONF"; then ok "NVIDIA driver loads before the login screen (from the next boot)"
        else failed=1; fi
    fi
    if need_intel_firmware; then spin "Intel GPU firmware" sudo dnf install -y intel-gpu-firmware || failed=1; fi
    if need_ddcutil; then spin "Monitor brightness over DDC (ddcutil)" sudo dnf install -y ddcutil || failed=1; fi
    if need_intel_vaapi; then spin "Intel video encoding (gameplay clips)" sudo dnf install -y libva-intel-media-driver || failed=1; fi
    return $failed
}
has_terra() { has_pkg terra-release; }
has_copr() { dnf copr list 2>/dev/null | grep -q '/lionheartp/Hyprland$'; }
ensure_terra() {
    has_terra && { ok "Terra repository (already enabled)"; return 0; }
    spin "Terra repository" sudo dnf install -y --nogpgcheck \
        --repofrompath "terra,https://repos.fyralabs.com/terra\$releasever" terra-release
}
ensure_repos() {
    local failed=0
    if ! has_pkg dnf5-plugins; then run sudo dnf install -y dnf5-plugins || failed=1; fi
    ensure_terra || failed=1
    if has_copr; then ok "COPR lionheartp/Hyprland (already enabled)"
    else spin "COPR lionheartp/Hyprland" sudo dnf copr enable -y lionheartp/Hyprland || failed=1; fi
    return $failed
}
# All in one go. If that fails, again without what can't be had, so one missing package doesn't cost the
# rest, and the ones left out are named
install_packages() {
    spin "Installing $# package(s)" sudo dnf install -y "$@" && return 0
    warn "Trying again without the packages that can't be installed"
    spin "Installing the others" sudo dnf install -y --skip-unavailable --skip-broken "$@"
    local left; mapfile -t left < <(missing_packages)
    (( ${#left[@]} )) || return 0
    err "Not installed: ${left[*]}"
    return 1
}
ready_packages() {
    [[ -z $(missing_packages) && -z $(old_quickshell) ]] && has_terra && has_copr \
        && has_pkg sddm-wayland-plasma && ! hardware_fixes_pending \
        && systemctl -q is-enabled NetworkManager bluetooth power-profiles-daemon 2>/dev/null
}
comp_packages() {
    step "Packages and repositories"
    local failed=0
    ensure_repos || failed=1

    swap_quickshell || failed=1
    local missing; mapfile -t missing < <(missing_packages)
    if (( ${#missing[@]} == 0 )); then ok "All ${#PACKAGES[@]} packages already installed"
    else
        info "${#missing[@]} of ${#PACKAGES[@]} packages to install (this is the long part)"
        install_packages "${missing[@]}" || failed=1
    fi

    # KWin as the greeter compositor; the default Weston one (sddm-wayland-generic) shows no cursor on
    # amdgpu. The two conflict, so swap rather than install alongside.
    if has_pkg sddm-wayland-plasma; then ok "Login screen compositor: KWin (already)"
    elif has_pkg sddm-wayland-generic; then
        spin "Login screen compositor: Weston → KWin" sudo dnf swap -y sddm-wayland-generic sddm-wayland-plasma || failed=1
    else spin "Login screen compositor: KWin" sudo dnf install -y sddm-wayland-plasma || failed=1; fi

    hardware_fixes || failed=1

    # Login unlocks the keyring: without pam_gnome_keyring.so, SDDM's "-auth optional pam_gnome_keyring.so"
    # line is skipped silently, the keyring stays locked, and apps (Vesktop, Zen…) pop up gnome-keyring's
    # "The login keyring did not get unlocked" password dialog after login
    if [[ -e /usr/lib64/security/pam_gnome_keyring.so ]] && grep -qE '^-?auth\s+optional\s+pam_gnome_keyring\.so' /etc/pam.d/sddm 2>/dev/null; then
        ok "Login unlocks the keyring"
    elif (( ! DRY_RUN )); then
        warn "SDDM doesn't unlock the keyring at login: check gnome-keyring-pam is installed and /etc/pam.d/sddm calls pam_gnome_keyring.so"
    fi

    # The portal config uses xdg-desktop-portal-gnome for the file picker; KDE's portal isn't used
    if has_pkg xdg-desktop-portal-kde && confirm "Remove xdg-desktop-portal-kde (KDE's file picker, not used here)?" yes no; then
        spin "Removed the KDE portal" sudo dnf remove -y xdg-desktop-portal-kde || failed=1
    fi

    local svc
    for svc in NetworkManager bluetooth power-profiles-daemon; do
        run sudo systemctl enable --now "$svc" || { warn "Couldn't enable $svc"; failed=1; }
    done
    ok "Services enabled (network, bluetooth, power profiles)"

    if (( failed )); then result fail "Some steps failed, see the log"
    else result done "${#PACKAGES[@]} packages · Terra · Hyprland COPR"; fi
}

update_packages() {
    step "Missing packages"
    local failed=0 missing
    swap_quickshell || failed=1
    mapfile -t missing < <(missing_packages)
    hardware_fixes || failed=1
    if (( ${#missing[@]} == 0 )); then ok "Nothing new to install"
    else
        info "New: ${missing[*]}"
        ensure_repos || failed=1
        install_packages "${missing[@]}" || failed=1
    fi
    if (( failed )); then result fail "See the log"
    elif (( ${#missing[@]} )); then result done "${#missing[@]} installed"
    else result done "All installed"; fi
}

check_packages() {
    step "Packages"
    local missing; mapfile -t missing < <(missing_packages)
    if (( ${#missing[@]} )); then info "Missing: ${missing[*]}"; result todo "${#missing[@]} missing, run ninomae update"
    else result done "All installed"; fi
}
