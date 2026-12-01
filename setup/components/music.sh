# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# YouTube Music

# Pear Desktop (th-ch's YouTube Music app, renamed; from Terra), named YouTube Music in the app search, with the
# Wayland flags and the shell's colour theme. Optional: off by default
comp_music() {
    step "YouTube Music"
    local failed=0
    if rpm -q pear-desktop >/dev/null 2>&1; then ok "Pear Desktop (already installed)"
    else
        ensure_terra || failed=1 # When the packages step was skipped
        spin "Installing Pear Desktop" sudo dnf install -y pear-desktop || failed=1
    fi
    (( failed )) && { result fail "Couldn't install Pear Desktop, see the log"; return; }
    ensure_colours
    run "$DOTFILES/themes/youtube-music/install-theme.sh"; case $? in
        0) ok "Launcher and theme set up"; result done "Pear Desktop · themed" ;;
        3) ok "Launcher set up"
           info "It's themed by itself once you've opened it once and closed it again"
           result done "Pear Desktop · themed after its first start" ;;
        *) result fail "Theme failed, see the log" ;;
    esac
}

ready_music() { return 1; } # Cheap to do again, and kept in step with the theme
