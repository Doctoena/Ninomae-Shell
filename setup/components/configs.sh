# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Configs: the links and your own copies

LINKED=0 BACKED_UP=0
link_one() {
    local target="$HOME/$1" source="$DOTFILES/$2"
    if [[ ! -e $source ]]; then warn "Missing in the repo, skipped: $2"; return 0; fi
    linked_right "$1|$2" && return 0
    if [[ -e $target || -L $target ]]; then
        run mkdir -p "$BACKUP_DIR/$(dirname "$1")"
        run mv "$target" "$BACKUP_DIR/$1" || return 1
        BACKED_UP=$((BACKED_UP + 1))
        info "Backed up your existing ~/$1"
    fi
    run mkdir -p "$(dirname "$target")"
    run ln -s "$source" "$target" || return 1
    LINKED=$((LINKED + 1))
}
config_newer() { # config_newer UNIT PATH: PATH was written since the user service UNIT started
    local since; since=$(systemctl --user show -P ActiveEnterTimestamp "$1" 2>/dev/null)
    since=$(date -d "${since:-x}" +%FT%T%:z 2>/dev/null) || return 1 # ISO: not every find reads systemd's own format
    [[ -n $(find "$2" -type f -newermt "$since" 2>/dev/null) ]]
}
comp_configs() {
    step "Configs"
    local failed=0 entry
    LINKED=0 BACKED_UP=0
    for entry in "${LINKS[@]}"; do link_one "${entry%%|*}" "${entry#*|}" || { err "Couldn't link ~/${entry%%|*}"; failed=1; }; done
    if (( LINKED )); then ok "Linked $LINKED of ${#LINKS[@]} configs"; else ok "All ${#LINKS[@]} configs already linked"; fi
    (( BACKED_UP )) && warn "$BACKED_UP existing file(s) moved to $BACKUP_DIR"
    run systemctl --user daemon-reload 2>/dev/null # Picks up the linked session target

    # Nautilus: folders open in it, and it's the file picker in other apps (config/xdg-desktop-portal)
    # Another one chosen in Settings → Advanced stays
    if ! grep -qs '^inode/directory=.' "${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list"; then
        run xdg-mime default org.gnome.Nautilus.desktop inode/directory && ok "Folders open in Nautilus"
    fi
    # Only when there's a new config for it to read: a restart closes an open file picker
    if { (( LINKED )) || config_newer xdg-desktop-portal "$DOTFILES/config/xdg-desktop-portal"; } \
        && systemctl --user -q is-active xdg-desktop-portal 2>/dev/null; then
        run systemctl --user restart xdg-desktop-portal
    fi
    # Hyprland's portal reads hypr/xdph.conf (the clip recorder's window picker) only when it starts
    if { (( LINKED )) || config_newer xdg-desktop-portal-hyprland "$DOTFILES/config/hypr/xdph.conf"; } \
        && systemctl --user -q is-active xdg-desktop-portal-hyprland 2>/dev/null; then
        run systemctl --user restart xdg-desktop-portal-hyprland
    fi

    # Each machine's own copies (git ignores them): the first time, from the shipped defaults
    local entry_copy made=()
    for entry_copy in "${LOCAL_COPIES[@]}"; do
        local mine="$DOTFILES/${entry_copy%%|*}" shipped="$DOTFILES/${entry_copy#*|}"
        [[ -f $mine || ! -f $shipped ]] && continue
        run cp "$shipped" "$mine" && made+=("${entry_copy%%|*}")
    done
    (( ${#made[@]} )) && ok "From the defaults: ${made[*]#config/}"

    # Settings that store absolute paths: point any other user's home in them at this one. Whole-path
    # matches only (followed by / or "), so a re-run changes nothing and /home/ann won't touch /home/anna
    local f="config/ninomae-shell/config.json" other
    if [[ -f "$DOTFILES/$f" ]]; then
        while IFS= read -r other; do
            [[ $other == "$HOME" ]] && continue
            run sed -i "s|\"$other\([/\"]\)|\"$HOME\1|g" "$DOTFILES/$f" && ok "Home paths in $f: $other → $HOME"
        done < <(grep -oE '"/home/[^/"]+[/"]' "$DOTFILES/$f" | sed -E 's/^"//; s/[/"]$//' | sort -u)
    fi

    # Copying the folder via USB/zip/cloud often drops the executable bit; scripts are run directly
    local fixed=0
    while IFS= read -r -d '' f; do
        if head -c 2 "$f" | grep -q '#!'; then run chmod +x "$f"; fixed=$((fixed + 1)); fi
    done < <(find "$DOTFILES/config" "$DOTFILES/themes" "$DOTFILES/setup" -type f \( -name '*.sh' -o -name '*.py' \) ! -perm -u+x -print0)
    (( fixed )) && ok "Made $fixed script(s) executable"

    spin "Font cache" fc-cache || failed=1

    if (( failed )); then result fail "Some links failed, see the log"
    elif (( BACKED_UP )); then result done "$LINKED linked · $BACKED_UP backed up"
    else result done "${#LINKS[@]} configs linked"; fi
}

put_back_yours() { # Within update_files: it uses its variables
    local f
    for f in "${mine_files[@]}"; do
        [[ -f $kept_dir/$f ]] || continue
        # Gone (no longer tracked), or set back before the pull: yours again. Otherwise the pull's update stands
        if [[ ! -f $DOTFILES/$f ]] || [[ " ${reset[*]} " == *" $f "* ]]; then
            run cp -p "$kept_dir/$f" "$DOTFILES/$f" && restored+=("${f#config/}")
        fi
    done
}
update_files() {
    step "Latest files"
    if [[ -d "$DOTFILES/.git" ]] && command -v git >/dev/null; then
        # Your own files (config.json, the app configs, bookmarks) aren't in git, or are about to stop being. A
        # pull that stops tracking a file deletes it, and refuses to run at all if you've changed it: keep a copy,
        # set an edited one back to git's version so the pull goes ahead, and put yours back after
        local kept_dir="$LOG_DIR/kept-before-update" f entry_copy reset=() restored=()
        ON_DIE=put_back_yours # Cancelled during the pull: they go back all the same
        local mine_files=("${KEEP_ACROSS_PULL[@]}")
        for entry_copy in "${LOCAL_COPIES[@]}"; do mine_files+=("${entry_copy%%|*}"); done
        run rm -rf "$kept_dir"
        for f in "${mine_files[@]}"; do
            [[ -f $DOTFILES/$f ]] || continue
            run mkdir -p "$kept_dir/$(dirname "$f")" && run cp -p "$DOTFILES/$f" "$kept_dir/$f" || continue
            if git -C "$DOTFILES" ls-files --error-unmatch -- "$f" >/dev/null 2>&1 \
                && ! git -C "$DOTFILES" diff --quiet -- "$f"; then
                run git -C "$DOTFILES" checkout -- "$f" && reset+=("$f")
            fi
        done
        local pulled=1 before; before=$(git -C "$DOTFILES" rev-parse HEAD)
        spin "git pull" git -C "$DOTFILES" pull --ff-only || pulled=0
        put_back_yours; ON_DIE=""
        (( ${#restored[@]} )) && ok "Kept yours: ${restored[*]}"
        # Hyprland may have reloaded while the pull had your keyboard layout out of place: load it again
        [[ " ${restored[*]} " == *" hypr/hyprland/keyboard.lua "* && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] \
            && run hyprctl reload >/dev/null
        if (( ! pulled )); then result fail "git pull failed (local changes?), see the log"
        elif [[ $(git -C "$DOTFILES" rev-parse HEAD) == "$before" ]]; then result done "Already the latest"
        else result done "Pulled the latest changes"; fi
        (( pulled ))
    else
        info "This folder isn't a git checkout, using the files as they are"
        result none "Not a git checkout"
    fi
}

check_links() {
    step "Config links"
    local entry bad=() broken
    for entry in "${LINKS[@]}"; do
        # shellcheck disable=SC2088 # The ~ is for the message, not a path
        linked_right "$entry" || bad+=("~/${entry%%|*}")
    done
    # Links left pointing at nothing (a moved or deleted folder). Apps' own lock files aside
    broken=$(find "$HOME/.config" -maxdepth 2 -xtype l ! -name 'Singleton*' 2>/dev/null | sed "s|^$HOME|~|" | tr '\n' ' ')
    (( ${#bad[@]} )) && warn "Not linked to this folder: ${bad[*]}"
    [[ -n $broken ]] && warn "Broken links: $broken"
    if (( ${#bad[@]} )); then result fail "${#bad[@]} not linked, run ninomae update"
    elif [[ -n $broken ]]; then result todo "Broken links in ~/.config"
    else result done "${#LINKS[@]} linked"; fi
}

check_settings() {
    step "Shell settings"
    local dir="$DOTFILES/config/ninomae-shell" f unreadable=0
    for f in config.json config.default.json window-rules.default.json; do
        if [[ ! -f $dir/$f ]]; then
            if [[ $f == config.json ]]; then info "No config.json yet: the shell makes it from the defaults"
            else warn "$f is missing"; unreadable=1; fi
        elif ! python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "$dir/$f" 2>/dev/null; then
            warn "$f isn't valid JSON"; unreadable=1
        fi
    done
    if (( unreadable )); then result fail "See above"; else result done "Readable"; fi
}

latest_backup_of() { # latest_backup_of ".config/hypr" → newest backup copy of it, if any
    local dir
    while IFS= read -r dir; do
        [[ -e "$dir/$1" || -L "$dir/$1" ]] && { echo "$dir/$1"; return 0; }
    done < <(ls -1d "$HOME"/.dotfiles-backup-* 2>/dev/null | sort -r)
    return 1
}

uninstall_links() {
    step "Configs"
    local entry target removed=0 put_back=0 backup
    for entry in "${LINKS[@]}"; do
        target="$HOME/${entry%%|*}"
        # Only links that point into this folder; anything else is yours and stays
        [[ -L $target && "$(readlink -f "$target")" == "$DOTFILES"/* ]] || continue
        run rm "$target" && removed=$((removed + 1))
        if backup=$(latest_backup_of "${entry%%|*}"); then
            run mv "$backup" "$target" && { put_back=$((put_back + 1)); info "Restored ~/${entry%%|*} from ${backup%/${entry%%|*}}"; }
        fi
    done
    ok "Removed $removed link(s), restored $put_back backup(s)"
    result done "$removed removed · $put_back restored"
}

linked_right() { # linked_right "home path|repo path"
    [[ -L $HOME/${1%%|*} && "$(readlink -f "$HOME/${1%%|*}")" == "$(readlink -f "$DOTFILES/${1#*|}")" ]]
}
ready_configs() {
    local entry
    for entry in "${LINKS[@]}"; do linked_right "$entry" || return 1; done
    for entry in "${LOCAL_COPIES[@]}"; do [[ -f $DOTFILES/${entry%%|*} ]] || return 1; done
}
