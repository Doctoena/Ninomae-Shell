# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Login screen

comp_sddm() {
    step "Login screen"
    ensure_colours
    local failed=0
    spin "SDDM theme" sudo "$DOTFILES/themes/sddm/install-theme.sh" || failed=1
    local current_dm
    current_dm="$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service 2>/dev/null || true)"
    if [[ $current_dm == sddm ]]; then ok "SDDM is the login manager"
    elif confirm "Make SDDM the login manager? (currently: ${current_dm:-none})"; then
        run sudo systemctl enable -f sddm.service && ok "SDDM enabled (from the next boot)" || failed=1
    else
        warn "Left the login manager as ${current_dm:-none}"
    fi
    if (( failed )); then result fail "See the log"; else result done "SDDM theme"; fi
}

# The installed login theme is older than this folder's (its files differ). Not installed: not outdated
SDDM_INSTALLED=/usr/share/sddm/themes/Ninomae
login_theme_outdated() {
    [[ -f $SDDM_INSTALLED/Main.qml ]] || return 1
    local f
    for f in Main.qml metadata.desktop fedora-symbolic.svg; do
        cmp -s "$DOTFILES/themes/sddm/Ninomae/$f" "$SDDM_INSTALLED/$f" || return 0
    done
    cmp -s "$DOTFILES/themes/sddm/99-ninomae-theme.conf" /etc/sddm.conf.d/99-ninomae-theme.conf || return 0
    return 1
}

update_login_screen() {
    step "Login screen"
    if [[ ! -f $SDDM_INSTALLED/Main.qml ]]; then info "The Ninomae login screen isn't installed"; result none "Not installed"; return; fi
    if login_theme_outdated; then
        # A new design: put in with sudo (the theme lives in /usr/share). It also syncs the colours and clock.
        # The password is asked up front when it's known before the pull; a design the pull brought asks here,
        # not under the spinner
        sudo -n true 2>/dev/null || sudo_keepalive
        if spin "Login screen theme" sudo "$DOTFILES/themes/sddm/install-theme.sh"; then
            result done "Updated (shows at the next login)"
        else result fail "See the log"; fi
    else
        # Same design: just the colours, wallpaper and clock format, which need no sudo
        run "$DOTFILES/themes/sddm/sync-theme.sh"
        ok "Login screen theme is the latest"
        result done "Latest, colours synced"
    fi
}

check_login_screen() {
    step "Login screen"
    if [[ ! -f $SDDM_INSTALLED/Main.qml ]]; then result none "Not installed"
    elif login_theme_outdated; then warn "The login screen is older than this folder's"; result todo "Outdated, run ninomae update"
    else ok "Login screen theme is the latest"; result done "Latest"; fi
}

ready_sddm() {
    [[ -f $SDDM_INSTALLED/Main.qml ]] && ! login_theme_outdated \
        && [[ "$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)")" == sddm.service ]]
}
