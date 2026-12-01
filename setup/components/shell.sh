# shellcheck shell=bash
# shellcheck disable=SC1010,SC2034,SC2154 # result done, and names the other setup files use
# Shell extras: Python helpers, the drawer plugin, colours

python_env() { # python_env [--upgrade]
    if [[ ! -x "$VENV/bin/python" ]]; then
        run mkdir -p "$(dirname "$VENV")"
        spin "Python environment" python3 -m venv "$VENV" || return 1
    fi
    if [[ ${1:-} != --upgrade ]] && python_works; then
        ok "Python helpers (already set up)"; return 0
    fi
    run "$VENV/bin/python" -m pip uninstall --quiet -y opencv-python-headless # Clashes with the contrib build
    # opencv contrib: the region selector's image detection needs cv2.ximgproc
    spin "Python helpers (colours, image search)" "$VENV/bin/python" -m pip install --quiet --upgrade \
        pip materialyoucolor pillow numpy opencv-contrib-python-headless
}
build_blobs() { # build_blobs [--if-needed]: with it, skip when the build matches Qt and the sources
    local plugin="$DOTFILES/config/quickshell/plugins/ninomae-blobs"
    local built="$HOME/.local/lib/qt6/qml/Ninomae/Blobs/.built-against"
    if [[ ${1:-} == --if-needed && -f $built && "$("$plugin/ensure-built.sh" --stamp 2>/dev/null)" == "$(cat "$built")" ]]; then
        ok "Gooey drawer plugin (up to date)"
        return 0
    fi
    if command -v cmake >/dev/null && rpm -q qt6-qtshadertools-devel >/dev/null 2>&1; then
        spin "Gooey drawer plugin (Ninomae.Blobs)" "$plugin/build.sh"
    else
        warn "Build tools missing (install the packages first), the shell falls back to plain drawers"
        return 1
    fi
}
# The colour files (theme.conf, matugen.css, …) aren't in git: matugen writes them from the wallpaper.
# The shell step makes them. Theme steps run on their own (--only steam) make them first if they're missing
make_colours() {
    local switch="$HOME/.config/quickshell/$QS_CONFIG/scripts/colors/switchwall.sh" wall mode=()
    # Your wallpaper, with its mode kept, when one is set. Without generated colours it's a first run: dark
    wall=$(jq -r '.background.wallpaperPath // ""' "$DOTFILES/config/ninomae-shell/config.json" 2>/dev/null)
    wall=${wall/#\~\//$HOME/}
    [[ -f $GENERATED/material_colors.scss ]] || mode=(--mode dark)
    if [[ -f $wall ]]; then
        spin "Colours from $(basename "$wall")" "$switch" --noswitch "${mode[@]}" && { finish_colours; return 0; }
    else
        wall="$DOTFILES/assets/wallpapers/purpgirl.png"
        [[ -f $wall ]] || wall="$(find "$DOTFILES/assets/wallpapers" -maxdepth 1 -type f 2>/dev/null | head -n1)"
        [[ -f $wall ]] || { warn "No wallpaper found in assets/wallpapers"; return 1; }
        spin "Colours from $(basename "$wall")" "$switch" --image "$wall" "${mode[@]}" && { finish_colours; return 0; }
    fi
    local m=dark
    (( ${#mode[@]} )) || [[ "$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null)" == *prefer-dark* ]] || m=light
    spin "Colours with matugen" matugen image "$wall" --type scheme-content --mode "$m" --source-color-index 0 \
        || { warn "Couldn't generate colours, pick a wallpaper from the shell after logging in"; return 1; }
    finish_colours
}
finish_colours() {
    # Safety net: if switchwall.sh failed partway (it works without Hyprland, from a TTY or another desktop),
    # make sure the terminal and Qt colours exist too
    if (( ! DRY_RUN )) && [[ ! -f "$GENERATED/terminal/sequences.txt" && -f "$GENERATED/material_colors.scss" ]]; then
        "$HOME/.config/quickshell/$QS_CONFIG/scripts/colors/applycolor.sh" >>"$LOG" 2>&1
    fi
    return 0
}
ensure_colours() {
    [[ -f "$DOTFILES/themes/sddm/Ninomae/theme.conf" ]] && return 0
    info "No colours yet: making them from the wallpaper first"
    make_colours
}
comp_shell() {
    step "Shell extras"
    local failed=0
    python_env || failed=1
    build_blobs --if-needed || failed=1
    if [[ -z $(missing_colours) ]] && (( ! REDO )); then ok "Wallpaper colours (already made)"
    else make_colours || failed=1; fi

    if (( failed )); then result fail "Partly done, see the log"; else result done "Helpers, drawer plugin, colours"; fi
}

update_shell() {
    step "Shell extras"
    local failed=0
    python_env --upgrade || failed=1
    build_blobs --if-needed || failed=1 # It has to match the installed Qt
    if (( failed )); then result fail "See the log"; else result done "Python helpers upgraded, plugin up to date"; fi
}

check_plugin() {
    step "Gooey drawer plugin"
    local plugin="$DOTFILES/config/quickshell/plugins/ninomae-blobs"
    local built="$HOME/.local/lib/qt6/qml/Ninomae/Blobs/.built-against"
    if [[ ! -f $built ]]; then result todo "Not built, run ninomae update"
    elif [[ "$("$plugin/ensure-built.sh" --stamp 2>/dev/null)" != "$(cat "$built")" ]]; then result todo "Out of date, run ninomae update"
    else result done "Up to date"; fi
}

check_colours() {
    step "Wallpaper colours"
    local missing; mapfile -t missing < <(missing_colours)
    if (( ${#missing[@]} )); then info "Missing: ${missing[*]}"; result todo "Pick a wallpaper to make them"
    else result done "All there"; fi
}

check_python() {
    step "Python helpers"
    if python_works; then result done "Working"
    else result todo "Missing or broken, run ninomae update"; fi
}

check_running() {
    step "Running shell"
    if ! pgrep -f "^qs -c $QS_CONFIG\$" >/dev/null; then result todo "Not running, Super+Ctrl+R starts it"; return; fi
    local log errors=0 pattern='TypeError|ReferenceError|SyntaxError| ERROR '
    # shellcheck disable=SC2011 # Quickshell's own folder names: no spaces or odd characters
    log=$(ls -t "${XDG_RUNTIME_DIR:-/run/user/$UID}"/quickshell/by-id/*/log.log 2>/dev/null | xargs -r grep -l "$QS_CONFIG/shell.qml" | head -n1)
    [[ -n $log ]] && errors=$(grep -acE "$pattern" "$log")
    if (( errors )); then
        info "Latest: $(grep -aE "$pattern" "$log" | tail -n1 | cut -c1-140)"
        result todo "$errors error line(s) in its log"
    else result done "Running, no errors in its log"; fi
}

missing_colours() { # The generated colour files that aren't there, one per line
    local f
    for f in "$GENERATED/material_colors.scss" "$GENERATED/terminal/sequences.txt" "$GENERATED/terminal/kitty-colors.conf" \
             "$DOTFILES/config/gtk-3.0/gtk.css" "$DOTFILES/config/gtk-4.0/gtk.css" \
             "$DOTFILES/config/fuzzel/fuzzel_theme.ini" "$DOTFILES/config/btop/themes/ninomae.theme"; do
        [[ -f $f ]] || echo "${f/#$HOME/\~}"
    done
}
python_works() { "$VENV/bin/python" -c "import materialyoucolor, PIL, numpy, cv2; cv2.ximgproc" 2>/dev/null; }
blobs_current() {
    local built="$HOME/.local/lib/qt6/qml/Ninomae/Blobs/.built-against"
    [[ -f $built && "$("$DOTFILES/config/quickshell/plugins/ninomae-blobs/ensure-built.sh" --stamp 2>/dev/null)" == "$(cat "$built")" ]]
}
ready_shell() { python_works && blobs_current && [[ -z $(missing_colours) ]]; }
