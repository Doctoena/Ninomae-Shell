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

# The installed splash is older than this folder's: its script differs, but for the colours filled in. Not installed (or
# another splash in use): not outdated
BOOT_INSTALLED=/usr/share/plymouth/themes/ninomae
boot_installed() { [[ -d $BOOT_INSTALLED && "$(plymouth-set-default-theme 2>/dev/null)" == ninomae ]]; }
boot_theme_outdated() {
    boot_installed || return 1
    [[ -r $BOOT_INSTALLED/ninomae.script ]] || return 0
    ! cmp -s <(grep -v '^Window.SetBackground' "$DOTFILES/themes/boot/plymouth/ninomae.script") \
        <(grep -v '^Window.SetBackground' "$BOOT_INSTALLED/ninomae.script")
}

update_boot() {
    step "Boot splash"
    if ! boot_installed; then info "The Ninomae boot splash isn't installed"; result none "Not installed"; return; fi
    if boot_theme_outdated; then
        sudo -n true 2>/dev/null || sudo_keepalive
        info "Rebuilding the boot image takes a minute or two"
        if spin "Plymouth theme" sudo "$DOTFILES/themes/boot/install-boot-theme.sh"; then result done "Updated (shows at the next boot)"
        else result fail "See the log"; fi
    else ok "Boot splash is the latest"; result done "Latest"; fi
}

check_boot() {
    step "Boot splash"
    if ! boot_installed; then result none "Not installed"
    elif boot_theme_outdated; then warn "The boot splash is older than this folder's"; result todo "Outdated, run ninomae update"
    else ok "Boot splash is the latest"; result done "Latest"; fi
}

ready_boot() { boot_installed && ! boot_theme_outdated; }
