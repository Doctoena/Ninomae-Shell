#!/usr/bin/env bash
# Ninomae boot splash: a Plymouth theme that starts what the login screen goes on with. The same frame, and in it the
# Fedora logo filling up over your wallpaper's colours (plymouth/ninomae.script draws it, this makes its pictures).
# Colours come from the matugen-generated SDDM theme.conf, and both are baked in: run it again after a new wallpaper.
#
#   sudo ./install-boot-theme.sh               install the boot splash
#   sudo ./install-boot-theme.sh --remove-grub undo the old Ninomae GRUB theme (back to the stock menu)
#   sudo ./install-boot-theme.sh --uninstall   remove the splash too (and any GRUB theme leftovers)
#        ./install-boot-theme.sh --build DIR   just render the splash into DIR (no root, for previews)
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
dotfiles="$(cd -- "$script_dir/../.." && pwd)"
colors_file="$dotfiles/themes/sddm/Ninomae/theme.conf"
fonts_dir="$dotfiles/assets/fonts"
plymouth_theme_dir="/usr/share/plymouth/themes/ninomae"
state_dir="/var/lib/ninomae-boot-theme"
# Left by the earlier GRUB theme; only used to clean it up
grub_theme_dir="/boot/grub2/themes/ninomae"
grub_default="/etc/default/grub"
grub_backup="/etc/default/grub.before-ninomae"
grub_fonts_script="/etc/grub.d/05_ninomae_fonts"

say() { printf '\033[1;35m::\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

color() { # color <key>: a hex colour from theme.conf
    local v
    v="$(sed -n "s/^$1=\"\?\(#[0-9a-fA-F]\{6\}\)\"\?/\1/p" "$colors_file" | head -1)"
    [[ -n "$v" ]] || die "colour '$1' missing from $colors_file"
    printf '%s' "$v"
}

rgb() { # rgb <#hex>: as Plymouth's scripts want it, "0.080, 0.075, 0.090"
    awk -v r="$((16#${1:1:2}))" -v g="$((16#${1:3:2}))" -v b="$((16#${1:5:2}))" 'BEGIN { printf "%.3f, %.3f, %.3f", r / 255, g / 255, b / 255 }'
}

build_plymouth() { # build_plymouth <dir>
    local d="$1" bg ink quiet primary on_primary sym words figures logo wallpaper name i
    bg="$(color background_color)"
    ink="$(color on_surface)"; quiet="$(color on_surface_variant)"
    primary="$(color primary)"; on_primary="$(color on_primary)"
    sym="$fonts_dir/ttf-material-symbols-variable/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf"
    words="$fonts_dir/google/RobotoFlex.ttf"; figures="$fonts_dir/google/Rubik.ttf"
    logo="$dotfiles/themes/sddm/Ninomae/fedora-symbolic.svg"
    mkdir -p "$d"
    cp "$script_dir/plymouth/ninomae.plymouth" "$d/ninomae.plymouth"
    sed -e "s/@background@/$(rgb "$bg")/g" "$script_dir/plymouth/ninomae.script" > "$d/ninomae.script"
    # The wallpaper's colours, as soft light: small, the script stretches it over the opening. The installed login
    # screen's wallpaper is the desktop's current one (sync-theme.sh)
    wallpaper=/usr/share/sddm/themes/Ninomae/wallpaper.jpg
    [[ -r "$wallpaper" ]] || wallpaper="$dotfiles/themes/sddm/Ninomae/wallpaper.jpg"
    magick "$wallpaper" -resize '320x180!' -blur 0x9 -modulate 62,120 -strip "$d/glow.png"
    # The frame's corners: its colour, but for a quarter circle
    magick -size 120x120 "xc:$bg" \( -size 120x120 xc:white -fill black -draw "circle 120,120 120,0" \) \
        -alpha off -compose CopyOpacity -composite -resize 30x30 "$d/corner-tl.png"
    magick "$d/corner-tl.png" -flop "$d/corner-tr.png"
    magick "$d/corner-tl.png" -flip "$d/corner-bl.png"
    magick "$d/corner-tl.png" -flip -flop "$d/corner-br.png"
    # The logo, and its badge in the foot
    magick -background none -density 1200 "$logo" -resize 380x380 -fill "$primary" -colorize 100 "$d/mark.png"
    magick -size 288x288 xc:none -fill "$primary" -draw "roundrectangle 0,0 287,287 96,96" \
        \( -background none -density 1200 "$logo" -resize 160x160 -fill "$on_primary" -colorize 100 \) \
        -gravity center -composite -resize 72x72 "$d/badge.png"
    # The steps on their track
    magick -size 2512x288 xc:none -fill "${ink}11" -stroke "${ink}17" -strokewidth 4 -draw "roundrectangle 2,2 2509,285 142,142" \
        -resize 628x72 "$d/track.png"
    magick -size 80x112 xc:none -fill "${ink}1f" -draw "roundrectangle 0,0 79,111 12,12" -resize 20x28 "$d/step-off.png"
    magick -size 80x112 xc:none -fill "${primary}99" -draw "roundrectangle 0,0 79,111 12,12" -resize 20x28 "$d/step-on.png"
    magick -size 80x112 xc:none -fill "$primary" -draw "roundrectangle 0,0 79,111 12,12" -resize 20x28 "$d/step-new.png"
    # The figure's digits, all one height
    for i in 0 1 2 3 4 5 6 7 8 9; do
        magick -background none -fill "$ink" -font "$figures" -pointsize 78 "label:$i" "$d/digit-$i.png"
    done
    magick -background none -fill "$quiet" -font "$words" -pointsize 26 label:% -gravity south -splice 0x13 "$d/percent.png"
    # Icons, by their Material Symbols codepoints: power, lock
    magick -background none -fill "$primary" -font "$sym" -pointsize 44 label:$'\ue8ac' -trim +repage "$d/power.png"
    magick -background none -fill "$primary" -font "$sym" -pointsize 28 label:$'\ue897' -trim +repage "$d/lock.png"
    magick -size 48x48 xc:none -fill "$ink" -draw "circle 23.5,23.5 23.5,0" -resize 12x12 "$d/bullet.png"
    # The words
    name="$(sed -n 's/^NAME="\?\([^"]*\)"\?$/\1/p' /etc/os-release | head -1)"
    say_big() { magick -background none -fill "$ink" -stroke "$ink" -strokewidth 0.35 -font "$words" -pointsize 21 "label:$2" "$d/words-$1.png"; }
    say_small() { magick -background none -fill "$quiet" -font "$words" -pointsize 17 "label:$2" "$d/words-$1.png"; }
    say_big name "${name:-Linux}"
    say_big updates "Installing updates"
    say_big upgrade "Upgrading ${name:-Linux}"
    say_big firmware "Updating firmware"
    say_small start "Starting up"
    say_small network "Connecting to the network"
    say_small login "Opening the login screen"
    say_small off "Shutting down"
    say_small restart "Restarting"
    say_small keep-on "Don't turn off your computer"
}

install_plymouth() {
    say "Installing Plymouth"
    dnf install -y plymouth plymouth-scripts plymouth-plugin-script plymouth-plugin-label
    install -d -m 0700 "$state_dir"
    [[ -e "$state_dir/plymouth-theme.before" ]] || (plymouth-set-default-theme 2>/dev/null || echo bgrt) > "$state_dir/plymouth-theme.before"
    say "Building the boot splash"
    # Beside the old one, which stays if this fails
    rm -rf "$plymouth_theme_dir.new"
    build_plymouth "$plymouth_theme_dir.new"
    rm -rf "$plymouth_theme_dir"
    mv "$plymouth_theme_dir.new" "$plymouth_theme_dir"
    chown -R root:root "$plymouth_theme_dir"; find "$plymouth_theme_dir" -type f -exec chmod 0644 {} +
    say "Setting the splash and rebuilding the initramfs (this takes a minute)"
    plymouth-set-default-theme -R ninomae
}

remove_grub_theme() {
    local changed=0
    if [[ -e "$grub_backup" ]]; then
        cp -a "$grub_backup" "$grub_default" && rm -f "$grub_backup"
        say "Restored the original $grub_default"; changed=1
    fi
    if [[ -e "$grub_fonts_script" ]]; then rm -f "$grub_fonts_script"; changed=1; fi
    if [[ -e "$grub_theme_dir" ]]; then rm -rf "$grub_theme_dir"; changed=1; fi
    if (( changed )); then
        say "Regenerating the GRUB config"
        grub2-mkconfig -o /boot/grub2/grub.cfg
        say "GRUB is back to the stock menu"
    else
        say "No Ninomae GRUB theme found; nothing to undo"
    fi
}

uninstall() {
    remove_grub_theme
    if [[ -e "$state_dir/plymouth-theme.before" ]] && command -v plymouth-set-default-theme >/dev/null; then
        plymouth-set-default-theme -R "$(<"$state_dir/plymouth-theme.before")" || true
        say "Restored the previous boot splash"
    fi
    rm -rf "$plymouth_theme_dir" "$state_dir"
    say "Plymouth itself is still installed; remove it with: sudo dnf remove plymouth"
}

need_root() { [[ ${EUID:-$(id -u)} -eq 0 ]] || die "run with sudo: sudo $0 ${1:-}"; }
command -v magick >/dev/null || die "ImageMagick (magick) is needed"

case "${1:-install}" in
    install)       need_root; install_plymouth; say "Done. You'll see it on the next boot." ;;
    --remove-grub) need_root "$1"; remove_grub_theme ;;
    --uninstall)   need_root "$1"; uninstall ;;
    --build)       [[ -n "${2:-}" ]] || die "usage: $0 --build DIR"
                   build_plymouth "$2"; say "Rendered into $2" ;;
    -h|--help)     sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//' ;;
    *)             die "unknown option: $1 (see --help)" ;;
esac
