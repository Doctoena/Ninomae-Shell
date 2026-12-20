# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154 # The list's variables are lib.sh's
# ─────────────────────────────────────────────────────────────────────────────
#  An update started from Settings → About (setup/background.py sets NINOMAE_PROGRESS), sourced by install.sh: no
#  terminal to show the list in, so it's written to a file the page reads. Questions take the answer -y gives them,
#  and a password is asked for by the shell's own prompt (setup/askpass.sh).
# ─────────────────────────────────────────────────────────────────────────────

PROGRESS=${NINOMAE_PROGRESS:-}
PROGRESS_FILE="${XDG_RUNTIME_DIR:-/run/user/$UID}/ninomae-update.json" # Gone with the login session
PROGRESS_STATE=running PROGRESS_ERROR=""

json_text() { # json_text "text" → $JSON, quoted
    local t=$1
    t=${t//\\/\\\\} t=${t//\"/\\\"} t=${t//$'\n'/\\n} t=${t//$'\t'/ }
    JSON="\"${t//[[:cntrl:]]/}\""
}
progress_write() {
    [[ -n $PROGRESS ]] || return 0
    local i n=${#RES_STATUS[@]} parts="" needs="" status msg notes doing=""
    for i in "${!NAMES[@]}"; do
        status=wait msg="" notes=""
        if (( i < n )); then status=${RES_STATUS[i]} msg=${RES_MSG[i]} notes=${RES_NOTES[i]}
        elif (( i == n && IN_STEP )); then status=now; fi
        json_text "${NAMES[i]}"; parts+="${parts:+,}{\"name\":$JSON,\"status\":\"$status\""
        json_text "$msg"; parts+=",\"msg\":$JSON"
        json_text "${notes%$'\n'}"; parts+=",\"notes\":$JSON}"
    done
    for i in "${TODO[@]}"; do json_text "$i"; needs+="${needs:+,}$JSON"; done
    (( IN_STEP )) && { doing=${DOING:-${DETAIL[-1]:-}}; doing=${doing#✓ }; }
    json_text "$doing"; doing=$JSON
    json_text "$PROGRESS_ERROR"; local error=$JSON
    json_text "$LOG"
    # Written beside it and moved over it: the page never reads half a file
    printf '{"state":"%s","pid":%d,"error":%s,"doing":%s,"log":%s,"parts":[%s],"needs":[%s]}\n' \
        "$PROGRESS_STATE" $$ "$error" "$doing" "$JSON" "$parts" "$needs" >"$PROGRESS_FILE.new" \
        && mv -f "$PROGRESS_FILE.new" "$PROGRESS_FILE"
}
progress_end() { # progress_end done|failed ["why"]
    [[ -n $PROGRESS && $PROGRESS_STATE == running ]] || return 0
    PROGRESS_STATE=$1 PROGRESS_ERROR=${2:-}
    progress_write
}

if [[ -n $PROGRESS ]]; then
    INTERACTIVE=0 # background.py's terminal is there for sudo, nobody is looking at it
    export SUDO_ASKPASS="$DOTFILES/setup/askpass.sh"
    sudo() { if [[ $1 == -n ]]; then command sudo "$@"; else command sudo -A "$@"; fi; }
    export -f sudo # The theme scripts' sudo too
    trap 'progress_end failed "It stopped before it was done"' EXIT
fi
