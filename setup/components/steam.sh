# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Steam: theme and plugins

millennium_enabled() { # millennium_enabled ID: on in Millennium's Settings → Plugins
    python3 -I -c 'import json, sys; c = json.load(open(sys.argv[1])); sys.exit(sys.argv[2] not in c.get("plugins", {}).get("enabledPlugins", []))' \
        "$HOME/.config/millennium/config.json" "$1" 2>/dev/null
}
# Millennium is built against OpenSSL 3, which Fedora 45 replaced with 4: without it Steam opens unthemed, its plugins off
need_openssl3() { ldd /usr/lib/millennium/libmillennium_x{64,86}.so 2>/dev/null | grep -qE 'lib(crypto|ssl)\.so\.3 => not found'; }
millennium_openssl() {
    need_openssl3 || return 0
    spin "OpenSSL 3 (Millennium needs it)" sudo dnf install -y openssl3-libs openssl3-libs.i686 \
        || { warn "Couldn't install OpenSSL 3, so Millennium can't load"; return 1; }
    pgrep -x steam >/dev/null && needs_you "Steam: restart it (Exit Steam, then start it) to load Millennium"
    return 0
}
comp_steam() {
    step "Steam"
    ensure_colours
    if ! command -v steam >/dev/null; then info "Steam isn't installed"; result none "Steam isn't installed"; return; fi
    if [[ ! -d "$HOME/.steam/steam/ubuntu12_64" ]]; then
        info "Steam hasn't been opened yet. Open it once and sign in, then close it: a notification offers to theme it"
        result none "Offered once Steam has been opened"; return
    fi
    if pgrep -x steam >/dev/null && ! confirm "Steam is open and will be closed to theme it. Go ahead?" yes no; then
        needs_you "Steam: run ${c_bold}themes/steam/install-theme.sh${c_off} when it's convenient to close Steam"
        result skip "Left Steam open"; return
    fi
    info "Millennium (Steam client patcher), Material theme, notifications and Ninomae plugins:"
    if run_visible "$DOTFILES/themes/steam/install-theme.sh" && millennium_openssl; then
        result done "Theme, notifications and Ninomae plugins"
    else result fail "See the log"; fi
}

update_steam_plugin() {
    local reopen_steam=0 millennium=-1 status=skip openssl=0 # reopen_steam: closed here to update Millennium, so opened again at the end
    step "Steam: Millennium and plugins"
    remove_old_port_guard
    # The Ninomae plugin updates with this folder. It's put in here too if it isn't yet (turning it on
    # waits for Steam to be closed), and Steam has to restart to load a new copy
    if [[ -d /usr/lib/millennium ]]; then
        local plugin
        millennium_openssl || openssl=1
        # Millennium itself first (sudo: it lives in /usr/lib). Steam has to be closed to swap it: on a yes
        # it's closed for the rest of this step (the plugins below then go in without a restart) and opened again
        run_visible "$DOTFILES/themes/steam/install-theme.sh" --update-millennium; millennium=$?
        if (( millennium == 3 )); then
            if confirm "Close Steam to update Millennium? (it opens again afterwards)" yes no; then
                run_visible "$DOTFILES/themes/steam/install-theme.sh" --update-millennium --close-steam; millennium=$?
                pgrep -x steam >/dev/null || reopen_steam=1
            else needs_you "Steam: close it and run ${c_bold}ninomae update${c_off} again, to update Millennium"; fi
        fi
        (( millennium == 1 )) && warn "Couldn't update Millennium, see the log"
        run "$DOTFILES/themes/steam/install-theme.sh" --plugin; plugin=$?
        (( plugin == 3 )) && needs_you "Steam: close it and run ${c_bold}ninomae update${c_off} again, to turn on pause and resume in the launcher"
        (( plugin == 1 )) && warn "Couldn't put in the Ninomae plugin, see the log"
        [[ $(python3 -I "$STEAM_CONTROL" status) == outdated ]] \
            && needs_you "Steam: restart it (Exit Steam, then start it) to load the updated Ninomae plugin"
    fi
    if [[ -f $STEAM_PLUGIN ]]; then run_visible "$DOTFILES/themes/steam/install-theme.sh" --update-plugin; status=$?
    else info "Notifications plugin not installed"; fi
    if (( reopen_steam )) && (( ! DRY_RUN )); then
        # Detached, and without the installer's lock (fd 8), or the next run would say it's still running
        setsid -f steam >/dev/null 2>&1 </dev/null 8>&- && ok "Steam opened again"
    fi
    [[ $status == 10 ]] && (( ! reopen_steam )) && pgrep -x steam >/dev/null \
        && needs_you "Steam: restart it (Exit Steam, then start it) to load the updated notifications plugin"
    local mil=""; (( millennium == 10 )) && mil="Millennium updated · "
    if (( openssl )); then result fail "Couldn't install OpenSSL 3 for Millennium, see the log"; return; fi
    case $status in
        skip) if [[ -n $mil ]]; then result done "${mil}notifications plugin not installed"
              else result none "Notifications plugin not installed"; fi ;;
        0) result done "${mil}notifications plugin already the latest" ;;
        10) result done "${mil}notifications plugin updated" ;;
        *) result fail "${mil}notifications plugin download failed, see the log" ;;
    esac
}

check_steam() { # Millennium's theme, the notifications plugin and the Ninomae plugin
    step "Steam"
    if ! command -v steam >/dev/null; then result none "Steam isn't installed"; return; fi
    if [[ ! -d /usr/lib/millennium ]]; then
        info "Without Millennium the launcher can't pause or resume Steam's downloads, or save launch options"
        result none "Not themed, run themes/steam/install-theme.sh"; return
    fi
    local missing=() f
    # Not executable (an update from before that was fixed left them so): Steam starts but never opens a window
    for f in /usr/lib/millennium/libmillennium_{pvs64,luavm_*}; do
        [[ -f $f && ! -x $f ]] && { warn "Millennium's ${f##*/} isn't executable, so Steam won't open"; missing+=(millennium); break; }
    done
    if need_openssl3; then warn "Millennium can't load without OpenSSL 3"; missing+=(millennium); fi
    if [[ -f $STEAM_THEME/skin.json ]]; then ok "Material theme"; else warn "Material theme missing"; missing+=(theme); fi
    if [[ -f $STEAM_PLUGIN ]] && millennium_enabled "$STEAM_PLUGIN_ID"; then ok "Notifications plugin"
    else warn "Notifications plugin missing or off (Steam keeps its own pop-ups)"; missing+=(notifications); fi
    case $(python3 -I "$STEAM_CONTROL" status) in
        on) ok "Ninomae plugin, working" ;;
        installed) ok "Ninomae plugin, works while Steam runs" ;;
        outdated) warn "Ninomae plugin updated, restart Steam to load it"; missing+=(restart) ;;
        unreachable) warn "Ninomae plugin isn't answering, restart Steam (then ninomae update if it still doesn't)"; missing+=(restart) ;;
        *) warn "Ninomae plugin isn't on"; missing+=(ninomae) ;;
    esac
    if (( ! ${#missing[@]} )); then result done "Theme, notifications and Ninomae plugins"
    elif [[ " ${missing[*]} " == *" millennium "* ]]; then result todo "Run ninomae update to repair Millennium"
    elif [[ ${missing[*]} == restart ]]; then result todo "Restart Steam to load the Ninomae plugin"
    elif [[ ${missing[*]} == ninomae ]]; then result todo "Close Steam and run ninomae update"
    else result todo "Close Steam and run themes/steam/install-theme.sh"; fi
}

uninstall_steam_plugin() {
    step "Steam plugins"
    remove_old_port_guard
    local drop=() # Millennium plugin ids to turn off
    if [[ -L $NINOMAE_PLUGIN ]]; then # The shell's own: it goes with the shell
        run rm -f "$NINOMAE_PLUGIN" && drop+=(ninomae) && ok "Ninomae plugin removed"
    fi
    if [[ -f $STEAM_PLUGIN ]] && confirm "Remove the Steam notifications plugin? (Steam goes back to its own pop-ups)"; then
        run rm -f "$STEAM_PLUGIN" && drop+=("$STEAM_PLUGIN_ID") && ok "Notifications plugin removed"
    fi
    if (( ! ${#drop[@]} )); then result none "Nothing removed"; return; fi
    local cfg="$HOME/.config/millennium/config.json"
    if [[ -f $cfg ]] && (( ! DRY_RUN )); then
        python3 - "$cfg" "${drop[@]}" <<'PY' >>"$LOG" 2>&1
import json, sys
p, drop = sys.argv[1], sys.argv[2:]
c = json.load(open(p))
enabled = c.get("plugins", {}).get("enabledPlugins", [])
if any(d in enabled for d in drop):
    enabled[:] = [e for e in enabled if e not in drop]
    json.dump(c, open(p, "w"), indent=4)
PY
    fi
    info "Takes effect when Steam restarts"
    result done "Removed"
}

# Until 2026-11-03 pause and resume went through Steam's debugging port, kept to the desktop by a firewall rule
# (a system service, installed with sudo). The plugin needs neither: what an older install put in goes
remove_old_port_guard() {
    [[ -e /etc/systemd/system/ninomae-steam-port-guard@.service ]] || return 0
    info "Removing the Steam port guard, which the Ninomae plugin replaces (needs sudo)"
    run sudo sh -c 'systemctl disable --now "ninomae-steam-port-guard@$1.service" 2>/dev/null
        rm -f /etc/systemd/system/ninomae-steam-port-guard@.service /etc/ninomae/steam-port-guard.nft.in
        rmdir /etc/ninomae 2>/dev/null; systemctl daemon-reload
        nft destroy table inet ninomae_steam_port 2>/dev/null; true' sh "$(id -u)" \
        && ok "Steam port guard removed" || warn "Couldn't remove the Steam port guard"
}

ready_steam() {
    [[ -d /usr/lib/millennium && -f $STEAM_THEME/skin.json && -f $STEAM_PLUGIN ]] && millennium_enabled "$STEAM_PLUGIN_ID" || return 1
    need_openssl3 && return 1
    case $(python3 -I "$STEAM_CONTROL" status) in on|installed) return 0 ;; esac
    return 1
}
