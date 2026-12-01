# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Boot splash

comp_boot() {
    step "Boot splash"
    ensure_colours
    info "Rebuilding the boot image takes a minute or two"
    if spin "Plymouth theme" sudo "$DOTFILES/themes/boot/install-boot-theme.sh"; then result done "Plymouth theme"
    else result fail "See the log"; fi
}

ready_boot() { [[ "$(plymouth-set-default-theme 2>/dev/null)" == ninomae ]]; }
