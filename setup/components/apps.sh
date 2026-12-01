# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# App themes

vesktop_running() { pgrep -x vesktop >/dev/null || pgrep -f "/vesktop/vesktop" >/dev/null; }
# Vesktop has to be closed while its theme is installed: offer to close it, then reopen it afterwards
discord_theme() {
    local reopen=0
    if vesktop_running; then
        if ! confirm "Vesktop is open and has to close for its theme. Close it (it reopens afterwards)?" yes no; then
            needs_you "Discord: quit Vesktop (tray icon → Quit), then run ${c_bold}themes/discord/install-theme.sh${c_off}"
            return 2
        fi
        if (( ! DRY_RUN )); then
            pkill -x vesktop; pkill -f "/vesktop/vesktop"
            local _; for _ in $(seq 20); do vesktop_running || break; sleep 0.5; done
            vesktop_running && { warn "Vesktop didn't close"; return 1; }
        fi
        reopen=1
    fi
    local failed=0
    run "$DOTFILES/themes/discord/install-theme.sh" || failed=1
    # Opened again even if the theme failed, without the installer's lock (8)
    (( reopen && ! DRY_RUN )) && setsid -f vesktop >/dev/null 2>&1 </dev/null 8>&-
    return $failed
}
comp_apps() {
    step "App themes"
    ensure_colours
    local did=() failed=0
    if command -v code >/dev/null || command -v codium >/dev/null; then
        run "$DOTFILES/themes/vscode/install-theme.sh" && { ok "VS Code: Ninomae theme selected"; did+=("VS Code"); } || failed=1
    else info "VS Code isn't installed, skipped"; fi
    if [[ -f "$HOME/.var/app/app.zen_browser.zen/.zen/profiles.ini" || -f "$HOME/.zen/profiles.ini" ]]; then
        run "$DOTFILES/themes/zen/apply-theme.sh" && { ok "Zen: theme copied into your profiles"; did+=("Zen"); } || failed=1
    else
        info "Zen hasn't been opened yet: it's themed by itself the first time it is"
    fi
    if command -v vesktop >/dev/null; then
        discord_theme; case $? in
            0) ok "Discord (Vesktop): theme installed"; did+=("Discord") ;;
            2) info "Discord: left Vesktop open" ;;
            *) err "Discord: theme failed; see the log"; failed=1 ;;
        esac
    else info "Vesktop isn't installed, skipped"; fi
    if (( failed )); then result fail "Some themes failed, see the log"
    elif (( ${#did[@]} )); then result done "$(IFS=,; echo "${did[*]}" | sed 's/,/, /g')"
    else result none "None of these apps are set up yet"; fi
}

update_apps() {
    step "App themes"
    local did=()
    [[ -f "$HOME/.var/app/app.zen_browser.zen/.zen/profiles.ini" || -f "$HOME/.zen/profiles.ini" ]] \
        && run "$DOTFILES/themes/zen/apply-theme.sh" && did+=("Zen")
    command -v vesktop >/dev/null && discord_theme && did+=("Discord")
    command -v pear-desktop >/dev/null && run "$DOTFILES/themes/youtube-music/install-theme.sh" && did+=("YouTube Music")
    if (( ${#did[@]} )); then ok "Re-applied: ${did[*]}"; result done "${did[*]}"; else result none "Nothing to re-apply"; fi
}

ready_apps() { return 1; } # Cheap to do again, and kept in step with the theme
