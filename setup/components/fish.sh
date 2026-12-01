# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# fish as the login shell

comp_fish() {
    step "Login shell"
    local fish_path; fish_path="$(command -v fish || true)"
    if [[ -z $fish_path ]]; then warn "fish isn't installed"; result none "fish isn't installed"
    elif [[ "$(getent passwd "$USER" | cut -d: -f7)" == "$fish_path" ]]; then ok "Already fish"; result done "fish (already)"
    elif run sudo chsh -s "$fish_path" "$USER"; then ok "fish from your next login"; result done "fish"
    else result fail "chsh failed, see the log"; fi
}

uninstall_shell() {
    step "Login shell"
    local fish_path bash_path; fish_path="$(command -v fish || true)"; bash_path="$(command -v bash)"
    if [[ -z $fish_path || "$(getent passwd "$USER" | cut -d: -f7)" != "$fish_path" ]]; then result none "Not fish"; return; fi
    if confirm "Switch your login shell back to bash?"; then
        run sudo chsh -s "$bash_path" "$USER" && { ok "bash from your next login"; result done "Back to bash"; } || result fail "chsh failed"
    else result skip "Kept fish"; fi
}
ready_fish() { local f; f=$(command -v fish) && [[ "$(getent passwd "$USER" | cut -d: -f7)" == "$f" ]]; }
