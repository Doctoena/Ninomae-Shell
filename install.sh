#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  Ninomae dotfiles installer (Fedora)
#
#  Usage:  ./install.sh [mode] [options]
#
#  Modes
#    (none)          Install: pick what to set up from a checklist
#    --update        Update an existing install: latest files, missing packages,
#                    new links, Python helpers, drawer plugin, Millennium and
#                    the Steam plugins, login screen
#    --uninstall     Remove the config links and put back what they replaced
#                    (packages and system themes stay)
#    --check         See if everything is in place (links, settings, packages, the
#                    drawer plugin, colours, the running shell). Changes nothing
#    --news          What the last update brought. Changes nothing
#
#  In fish, `ninomae update`, `ninomae check` and `ninomae news` run these
#
#  Options
#    --dry-run       Show what would happen, change nothing
#    -y, --yes       No questions: use the defaults (or the --no-* choices). Nothing that is open gets closed
#    --redo          Set up again what already is (install skips it)
#    --no-packages   Skip repositories and packages
#    --no-sddm       Skip the login screen theme
#    --no-boot       Skip the boot splash (off by default anyway)
#    --boot          Include the boot splash
#    --music         Include YouTube Music (Pear Desktop, themed; off by default)
#    --no-steam      Skip the Steam theme
#    --no-shell      Don't make fish the login shell (uninstall: don't offer bash)
#    --keyboard K    Keyboard layout for the desktop and login screen, as xkb names it:
#                    us, de, fr, gb, us:dvorak, de:nodeadkeys… (qwerty and dvorak work too).
#                    Default: the one this computer uses now
#    --only a,b      Only these components, with no checklist (install mode): packages, codecs, configs,
#                    shell, apps, steam, music, sddm, boot, fish
#    --skip a,b      Everything except these components
#    -h, --help      Show this help
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

DOTFILES="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_HOME="$HOME/Ninomae-Shell" # Where the folder has to live (matugen's config points here)
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
ORIG_ARGS=("$@") # Kept for re-running from $DOTFILES_HOME after the folder is moved there

MODE=install DRY_RUN=0 ASSUME_YES=0 KEYBOARD="" REDO=0 ONLY=0 MODE_GIVEN=0
declare -A FORCE=() # Component choices from --no-*/--boot flags: key → on|off

usage() { # The comment header at the top of this file
    awk 'NR == 1 { next } !/^#/ { exit } { sub(/^# ? ?/, ""); print }' "${BASH_SOURCE[0]}" | sed '1d;$d'
}
[[ " $* " == *" -h "* || " $* " == *" --help "* ]] && { usage; exit 0; } # Before the library starts a log

source "$DOTFILES/setup/lib.sh"
# shellcheck source=/dev/null
for f in progress common keyboard news; do source "$DOTFILES/setup/$f.sh"; done
# shellcheck source=/dev/null
for f in "$DOTFILES"/setup/components/*.sh; do source "$f"; done

while (( $# )); do
    case "$1" in
        --update) MODE=update MODE_GIVEN=1 ;;
        --uninstall) MODE=uninstall MODE_GIVEN=1 ;;
        --check) MODE=check MODE_GIVEN=1 ;;
        --news) MODE=news MODE_GIVEN=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -y|--yes) ASSUME_YES=1 ;;
        --redo) REDO=1 ;;
        --no-packages) FORCE[packages]=off ;;
        --no-sddm) FORCE[sddm]=off ;;
        --no-boot) FORCE[boot]=off ;;
        --boot) FORCE[boot]=on ;;
        --music) FORCE[music]=on ;;
        --no-steam) FORCE[steam]=off ;;
        --no-shell) FORCE[fish]=off ;;
        --keyboard)
            KEYBOARD=${2:-}; shift
            case $KEYBOARD in qwerty) KEYBOARD=us ;; dvorak) KEYBOARD=us:dvorak ;; esac ;;
        --only|--skip)
            [[ $# -ge 2 ]] || die "$1 needs a list, e.g. $1 configs,apps"
            for k in ${2//,/ }; do
                [[ " ${COMPONENT_KEYS[*]} " == *" $k "* ]] || die "Unknown component: $k (one of: ${COMPONENT_KEYS[*]})"
            done
            for key in "${COMPONENT_KEYS[@]}"; do
                if [[ ",$2," == *",$key,"* ]]; then [[ $1 == --only ]] && FORCE[$key]=on || FORCE[$key]=off
                elif [[ $1 == --only ]]; then FORCE[$key]=off; fi
            done
            [[ $1 == --only ]] && ONLY=1
            shift ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done
log "install.sh $MODE ${ORIG_ARGS[*]}"

if [[ $MODE == news ]]; then news_show all; rm -f "$LOG"; exit 0; fi # Only reads: no checks, no lock, no log kept

# One run at a time: two at once would install packages and move configs over each other
exec 8>"$LOG_DIR/install.lock"
flock -n 8 || die "The installer is already running in another terminal."

# ── Welcome ─────────────────────────────────────────────────────────────────
fedora_version="$(rpm -E %fedora 2>/dev/null || echo '?')"
RESTARTED=0; [[ -n ${NINOMAE_PULLED:-} && $MODE == update ]] && RESTARTED=1 # By update, after its pull
(( RESTARTED )) || banner "${MODE/#install/installer}" "Fedora $fedora_version · $USER"
(( DRY_RUN && ! RESTARTED )) && printf '  %sDry run: nothing will be changed%s\n' "$c_warn" "$c_off"

# ── Checks ──────────────────────────────────────────────────────────────────
(( EUID != 0 )) || die "Run this as your normal user, not root (sudo is used where needed)."
grep -q '^ID=fedora' /etc/os-release 2>/dev/null || die "This installer is written for Fedora."
command -v dnf >/dev/null || die "dnf not found."
if (( ! INTERACTIVE && ! ASSUME_YES )) && [[ $MODE != check ]]; then die "Not running in a terminal: add -y to install with the defaults."; fi
if [[ $MODE == install ]]; then
    free_gb=$(( $(df --output=avail -k "$HOME" | tail -1) / 1024 / 1024 ))
    (( free_gb < 4 )) && warn "Only ${free_gb} GB free in your home, the install needs about 4 GB"
fi

# Some configs (matugen's output paths) refer to ~/Ninomae-Shell directly, so the script auto puts the files into that directory and symlinks them
if [[ $DOTFILES != "$DOTFILES_HOME" ]]; then
    [[ $MODE == install ]] || die "Run this from $DOTFILES_HOME (where the installed copy lives)."
    section "Putting Ninomae-Shell at $DOTFILES_HOME"
    [[ $DOTFILES_HOME == "$DOTFILES"/* ]] && die "Can't move $DOTFILES into a folder inside itself."
    if [[ -e $DOTFILES_HOME || -L $DOTFILES_HOME ]]; then
        confirm "$DOTFILES_HOME already exists. Move it to $BACKUP_DIR and use this copy?" \
            || die "Left $DOTFILES_HOME alone. Move or remove it, or run $DOTFILES_HOME/install.sh instead."
        run mkdir -p "$BACKUP_DIR" && run mv "$DOTFILES_HOME" "$BACKUP_DIR/Ninomae-Shell" \
            || die "Couldn't move the old $DOTFILES_HOME aside."
        warn "Previous $DOTFILES_HOME moved to $BACKUP_DIR/Ninomae-Shell"
    fi
    if [[ $DOTFILES == "$HOME"/* ]]; then run mv "$DOTFILES" "$DOTFILES_HOME" || die "Couldn't move the folder."; ok "Moved from $DOTFILES"
    else run cp -a "$DOTFILES" "$DOTFILES_HOME" || die "Couldn't copy the folder."; ok "Copied from $DOTFILES"; fi
    if (( DRY_RUN )); then warn "Dry run continues from $DOTFILES"
    else cd "$DOTFILES_HOME" && exec bash "$DOTFILES_HOME/install.sh" "${ORIG_ARGS[@]}"; fi
fi

# Nothing asked for: open on what fits. A run that didn't finish, an install, or (below) the checklist
UNFINISHED="${XDG_STATE_HOME:-$HOME/.local/state}/ninomae-install/unfinished" # The components it still had to do
if (( INTERACTIVE && ! ASSUME_YES && ! MODE_GIVEN && ! ${#FORCE[@]} && ! REDO )); then
    if [[ -s $UNFINISHED ]]; then
        read -ra left <"$UNFINISHED"; names=()
        for key in "${left[@]}"; do names+=("$(component_name "$key")"); done
        printf '\n  The last run left: %s\n' "$(printf '%s · ' "${names[@]}" | sed 's/ · $//')"
        pick=$(choose_one "What would you like to do?" finish "Finish it|finish" "Choose what to set up|install" "Uninstall|uninstall") || die "Cancelled; nothing was changed."
    elif ready_configs; then
        pick=$(choose_one "Ninomae is installed. What would you like to do?" update "Update|update" "Change what's set up|install" \
            "Check everything|check" "Uninstall|uninstall") || die "Cancelled; nothing was changed."
    else pick=install; fi
    case $pick in
        finish) ONLY=1; for key in "${COMPONENT_KEYS[@]}"; do FORCE[$key]=off; done; for key in "${left[@]}"; do FORCE[$key]=on; done ;;
        *) MODE=$pick; [[ $MODE == install ]] || ORIG_ARGS+=("--$MODE") ;; # Update starts itself again with these
    esac
fi

# The nicer interface: offer gum (small, from Fedora's own repos) if it's missing
if (( INTERACTIVE && ! ASSUME_YES && ! DRY_RUN )) && [[ $MODE == install ]] && ! command -v gum >/dev/null; then
    if (( ! ONLY )) && confirm "Install gum for the nicer installer menus? (small, from Fedora's repos)"; then
        # shellcheck disable=SC2024 # The log is yours: written by this shell, not by sudo
        sudo dnf install -y gum >>"$LOG" 2>&1 && ok "gum installed" || warn "Couldn't install gum, using plain menus"
    fi
fi

sudo_keepalive() { # Ask for the password once, and keep sudo alive for the rest of the run
    (( DRY_RUN )) && return 0
    list_leave
    if [[ -n $PROGRESS ]]; then
        sudo -v; local s=$?
        qs -c Ninomae ipc call password "done" >/dev/null 2>&1 # The prompt can go
        (( s == 0 )) || die "It needs your password to go on"
    else sudo -v || die "sudo is required for the steps you picked."; fi
    # 8>&-: not the lock, or the next run would be told this one is still going until the sleep ends
    while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done >/dev/null 2>&1 8>&- &
}

# ─────────────────────────────────────────────────────────────────────────────
case $MODE in
install)
    # Pick what to set up (flags preset the checklist; -y takes it as is)
    items=()
    for c in "${COMPONENTS[@]}"; do
        label=${c%%|*} rest=${c#*|}; key=${rest%%|*} state=${rest#*|}
        [[ -n ${FORCE[$key]:-} ]] && state=${FORCE[$key]}
        items+=("$label|$key|$state")
    done
    if (( ONLY )); then
        chosen=(); for c in "${items[@]}"; do [[ $c == *"|on" ]] && { c=${c%|on}; chosen+=("${c##*|}"); }; done
    else mapfile -t chosen < <(choose_many "What should be set up?" "${items[@]}"); fi
    (( ${#chosen[@]} )) || die "Nothing picked; nothing to do."

    # Keyboard layout: --keyboard, else ask (preselecting what's set now, or this computer's layout)
    if [[ -n $KEYBOARD ]]; then
        keyboard_valid "$KEYBOARD" || die "--keyboard: xkb doesn't know \"$KEYBOARD\" (e.g. us, de, fr:azerty, us:dvorak)"
    elif (( ONLY )); then KEYBOARD=$(keyboard_current) # The one it has: --only asks about nothing else
    else
        kb_now=$(keyboard_current) kb_items=()
        [[ $kb_now == us || $kb_now == us:dvorak ]] || kb_items+=("$(keyboard_name "$kb_now")|$kb_now")
        kb_items+=("English (US)|us" "English (Dvorak)|us:dvorak" "Another layout…|other")
        KEYBOARD=$(choose_one "Keyboard layout? (desktop and login screen, Settings → Input can change it)" \
            "$kb_now" "${kb_items[@]}") || die "Cancelled; nothing was changed."
        while [[ $KEYBOARD == other ]] || ! keyboard_valid "$KEYBOARD"; do
            [[ $KEYBOARD == other ]] || warn "xkb doesn't know \"$KEYBOARD\""
            printf '\n    %sAn xkb layout code, with a variant after a colon: de, fr, gb, es, se, de:nodeadkeys, us:colemak\n    (all of them: localectl list-x11-keymap-layouts)%s\n    Layout: ' "$c_dim" "$c_off" >&2
            read -r KEYBOARD || die "Cancelled; nothing was changed."
        done
    fi

    needs_sudo=0 names=() doing=() ready=(); declare -A READY=() # Set up already: skipped, unless --redo
    for key in "${chosen[@]}"; do
        names+=("$(component_name "$key")")
        if (( ! REDO )) && "ready_$key"; then READY[$key]=1; ready+=("${names[-1]}")
        else
            doing+=("${names[-1]}")
            component_needs_sudo "$key" && needs_sudo=1
        fi
    done
    joined() { local out; printf -v out '%s · ' "$@"; echo "${out% · }"; }
    printf '\n'
    (( ${#doing[@]} )) && printf '  %sTo set up%s  %s\n' "$c_bold" "$c_off" "$(joined "${doing[@]}")"
    (( ${#ready[@]} )) && printf '  %sAlready%s    %s%s%s\n' "$c_bold" "$c_off" "$c_dim" "$(joined "${ready[@]}")" "$c_off"
    printf '  %sKeyboard%s   %s\n' "$c_bold" "$c_off" "$(keyboard_name "$KEYBOARD")"
    printf '\n  %sAnything replaced is backed up to %s%s\n' "$c_dim" "${BACKUP_DIR/#$HOME/\~}" "$( (( needs_sudo )) && echo '. You are asked for your password once')$c_off"
    confirm "Start?" || die "Cancelled; nothing was changed."
    if (( needs_sudo )); then
        curl -fsS --max-time 5 -o /dev/null https://repos.fyralabs.com 2>/dev/null || warn "Couldn't reach the package servers, package steps may fail"
        sudo_keepalive
    fi

    # Write the layout first: the configs and login screen steps both use it
    if [[ ! -f $KEYBOARD_LUA || $KEYBOARD != "$(keyboard_current)" ]]; then
        keyboard_set "$KEYBOARD" && ok "Keyboard layout: $(keyboard_name "$KEYBOARD")" || warn "Couldn't set the keyboard layout"
    fi
    list_start "Installing" "${names[@]}"
    left=("${chosen[@]}")
    (( DRY_RUN )) || { mkdir -p "$(dirname "$UNFINISHED")" && echo "${left[*]}" >"$UNFINISHED"; }
    failed_keys=()
    for i in "${!chosen[@]}"; do
        key=${chosen[i]}
        if [[ -n ${READY[$key]:-} ]]; then step "${names[i]}"; result skip "already set up"
        else "comp_$key"; fi
        [[ ${RES_STATUS[-1]} == fail ]] && failed_keys+=("$key")
        left=("${failed_keys[@]}" "${chosen[@]:i+1}")
        (( DRY_RUN )) || echo "${left[*]}" >"$UNFINISHED"
    done
    (( DRY_RUN || ${#failed_keys[@]} )) || rm -f "$UNFINISHED"
    report "Reboot (or log out) and pick the ${c_bold}Hyprland${c_off} session on the login screen" \
           "Re-run any time: ${c_bold}./install.sh${c_off} only changes what isn't set up yet (${c_bold}--redo${c_off} does it all)" \
           "Keep up to date with ${c_bold}./install.sh --update${c_off}"
    ;;

update)
    steps=(update_files update_packages update_codecs comp_configs update_shell update_steam_plugin update_login_screen update_boot update_apps)
    names=("Latest files" "Packages" "Codecs" "Configs" "Shell extras" "Steam" "Login screen" "Boot splash" "App themes")
    NAMES=("${names[@]}") # For the progress file, before the list starts
    [[ -n $PROGRESS ]] || (( DRY_RUN )) || rm -f "$PROGRESS_FILE" # Settings' last one is out of date now
    if (( ! RESTARTED )); then
        confirm "Update everything?" || die "Cancelled; nothing was changed."
        STEP_TOTAL=${#steps[@]}; echo; update_files; pulled=$?
        if (( pulled )) && ! confirm "Carry on with the files as they are?" no; then
            report "Sort out the pull (${c_bold}git -C ${DOTFILES/#$HOME/\~} status${c_off}), then update again"
            progress_end failed "The new files couldn't be fetched: no connection, or files you've changed are in the way"; exit 1
        fi
        # The rest runs from the files just pulled: this process has the old ones loaded, so it would miss
        # whatever packages, links and steps the pull added
        if (( ! DRY_RUN )); then
            NINOMAE_PULLED="${RES_STATUS[0]}|${RES_MSG[0]}" NINOMAE_LOG="$LOG" exec bash "$DOTFILES/install.sh" "${ORIG_ARGS[@]}"
        fi
    else
        STEP_NUM=1 RES_NAME=("Latest files") RES_STATUS=("${NINOMAE_PULLED%%|*}") RES_NOTES=("") RES_MSG=("${NINOMAE_PULLED#*|}")
        unset NINOMAE_PULLED NINOMAE_LOG # Not for what this starts (the shell, Steam)
    fi
    # Noted before the rest, which may not get to the end
    pulled=no news=0; [[ ${RES_MSG[0]} == Pulled* ]] && pulled=yes
    news_mark $pulled && news=1
    # Only installing new packages, a hardware fix, a codec swap, a new login screen or boot splash needs it
    [[ -n $(missing_packages) || -n $(old_quickshell) ]] || hardware_fixes_pending || { rpmfusion_free && codec_swaps_pending; } \
        || login_theme_outdated || boot_theme_outdated || [[ -e /etc/systemd/system/ninomae-steam-port-guard@.service ]] && sudo_keepalive
    list_start "Updating" "${names[@]}"
    (( LIVE || DRY_RUN )) || print_part 0
    for s in "${steps[@]:1}"; do "$s"; done
    report "Check everything any time: ${c_bold}ninomae check${c_off}"
    (( news )) && { news_show short; echo; }
    if [[ -n $PROGRESS ]]; then progress_end "done"; exit $(( REPORT_FAILED > 0 )); fi # Restarting is the page's button
    # A running shell keeps the old files loaded until it restarts
    if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && pgrep -f "^qs -c $QS_CONFIG\$" >/dev/null && (( ! DRY_RUN )); then
        if confirm "Restart the shell now to load the update?"; then
            # 8>&-: the new shell mustn't inherit the installer's lock (fd 8), or it, and every app it starts,
            # would hold it and the next run would say the installer is already running
            "$DOTFILES/config/hypr/hyprland/scripts/restart_shell.sh" "$QS_CONFIG" 8>&- && ok "Shell restarted"
        else info "Restart it later with Super+Ctrl+R"; fi
    fi
    ;;

check)
    steps=(check_links check_settings check_packages check_plugin check_steam check_login_screen check_boot check_colours check_python check_running)
    list_start "Checking" "Config links" "Settings" "Packages" "Drawer plugin" "Steam" "Login screen" "Boot splash" "Colours" "Python helpers" "Running shell"
    for s in "${steps[@]}"; do "$s"; done
    if flagged; then report "Fix what's flagged with ${c_bold}ninomae update${c_off}"; else report; fi
    (( REPORT_TODO )) && REPORT_FAILED=1 # A check passes only when nothing is flagged
    ;;

uninstall)
    keep_fish=0; [[ ${FORCE[fish]:-} == off ]] && keep_fish=1 # --no-shell
    printf '\n  %sUninstall will%s\n' "$c_bold" "$c_off"
    info "remove the config links that point into ${DOTFILES/#$HOME/\~}"
    info "put back the files they replaced, from your newest backups"
    info "remove the Ninomae Steam plugin, and offer to remove the notifications one$( (( keep_fish )) || echo ', and switch back to bash')"
    printf '\n  %sPackages, the login screen and boot themes, and this folder stay%s\n\n' "$c_dim" "$c_off"
    (( ASSUME_YES )) || confirm "Uninstall?" no || die "Cancelled; nothing was changed."
    names=("Configs" "Steam plugins" "Login shell"); (( keep_fish )) && unset 'names[2]'
    list_start "Uninstalling" "${names[@]}"
    (( DRY_RUN )) || rm -f "$UNFINISHED"
    uninstall_links; uninstall_steam_plugin
    (( keep_fish )) || uninstall_shell
    report "Log out to leave this desktop; the packages are still installed if you come back" \
           "Remove packages yourself if you like, e.g. ${c_bold}sudo dnf remove hyprland quickshell${c_off}"
    ;;
esac
exit $(( REPORT_FAILED > 0 ))
