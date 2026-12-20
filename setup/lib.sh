# shellcheck shell=bash
# ─────────────────────────────────────────────────────────────────────────────
#  Installer UI and bookkeeping, sourced by install.sh.
#  Layout: a checklist of parts that updates in place, with detail only under the one running and under
#  what went wrong. Piped, in a dry run or in a tiny terminal it's one plain line per part instead.
#  gum (https://github.com/charmbracelet/gum, in Fedora's repos) is used for the checklist and
#  yes/no questions when it's installed and we're on a terminal; everything has a plain fallback.
# ─────────────────────────────────────────────────────────────────────────────

# ── Colours (lilac → pink, like the theme) ─────────────────────────────────
INTERACTIVE=0; [[ -t 0 && -t 1 ]] && INTERACTIVE=1
c_acc=$'\e[38;5;183m' c_pink=$'\e[38;5;218m' c_bold=$'\e[1m' c_ok=$'\e[38;5;114m' c_warn=$'\e[38;5;222m'
c_err=$'\e[38;5;210m' c_dim=$'\e[2m' c_line=$'\e[38;5;103m' c_off=$'\e[0m'
[[ -t 1 && -z ${NO_COLOR:-} ]] || c_acc='' c_pink='' c_bold='' c_ok='' c_warn='' c_err='' c_dim='' c_line='' c_off=''
ACCENT_256=183

use_gum() { (( INTERACTIVE )) && command -v gum >/dev/null; }
COLS=$( (( INTERACTIVE )) && tput cols 2>/dev/null || echo 80 )
WIDTH=$(( COLS < 82 ? COLS - 4 : 78 )) # Content width (boxes, rules), with a 2-column margin

# ── Log: every command's output goes here; the screen only shows a summary ──
LOG_DIR="$HOME/.cache/ninomae-install"
mkdir -p "$LOG_DIR"
find "$LOG_DIR" -name '*.log' -mtime +30 -delete 2>/dev/null # Keep a month of logs
LOG="${NINOMAE_LOG:-$LOG_DIR/$(date +%Y%m%d-%H%M%S).log}" # Set when the installer restarts itself: one log per run
: >>"$LOG"
log() { # Without the colours some messages carry
    local m=$* c
    for c in "$c_bold" "$c_off"; do [[ -n $c ]] && m=${m//"$c"/}; done
    printf '[%(%H:%M:%S)T] %s\n' -1 "$m" >>"$LOG"
}

# ── Text helpers ────────────────────────────────────────────────────────────
# fit "text" N: cut plain text to N visible characters, with an ellipsis
fit() { local t=$1 n=$2; (( ${#t} > n )) && t="${t:0:n-1}…"; printf '%s' "$t"; }

banner() { # banner "what this run is" "system info"
    printf '\n  %s◆%s %sNinomae%s  %s%s · %s%s\n' "$c_acc" "$c_off" "$c_bold" "$c_off" "$c_dim" "$1" "$2" "$c_off"
}
section() { # section "Title": a heading outside the steps
    printf '\n  %s◆%s %s%s%s\n' "$c_acc" "$c_off" "$c_bold" "$*" "$c_off"
    log "== $*"
}

# ── Lines: inside a step they're its details, outside one they're printed ──
IN_STEP=0
line() { printf '    %s%s%s %s\n' "$2" "$1" "$c_off" "$3"; }
ok()   { log "ok: $*"; if (( IN_STEP )); then step_line "✓ $*"; else line ✓ "$c_ok" "$*"; fi; }
info() { log "info: $*"; if (( IN_STEP )); then step_line "$*"; else line · "$c_dim" "$*"; fi; }
warn() { log "warn: $*"; if (( IN_STEP )); then step_note "! $*"; else line '!' "$c_warn" "$*"; fi; }
err()  { log "error: $*"; if (( IN_STEP )); then step_note "✗ $*"; else line ✗ "$c_err" "$*"; fi; }
ON_DIE="" # A function to run if the run is cut short: puts right what is half done
die()  { local undo=$ON_DIE; ON_DIE=""; [[ -n $undo ]] && "$undo"; list_leave; IN_STEP=0; printf '\n  %s✗ %s%s\n\n' "$c_err" "$*" "$c_off" >&2; log "fatal: $*"; progress_end failed "$*"; exit 1; }

# ── Running commands ────────────────────────────────────────────────────────
dry() { log "dry run: $*"; printf '    %s[dry-run] %s%s\n' "$c_dim" "$(fit "$*" $((WIDTH - 14)))" "$c_off"; }
# run CMD…: runs it (output to the log), or only shows it in dry-run mode
run() {
    log "\$ $*"
    if (( DRY_RUN )); then dry "$@"; return 0; fi
    "$@" >>"$LOG" 2>&1 8>&- # 8: the lock. Whatever is started here may outlive the run
}
# run_visible CMD…: like run, but the command's own output is shown as well as logged, for steps
# that talk to the user (the Steam theme's installer, say)
run_visible() {
    log "\$ $*"
    if (( DRY_RUN )); then dry "$@"; return 0; fi
    if (( LIVE )) && sudo -n true 2>/dev/null; then background "$CUR_STEP" "$@"; local s=$?; rm -f "$OUT"; return "$s"; fi
    list_leave # It may ask for a password: out of the list's way
    "$@" 2>&1 8>&- | tee -a "$LOG" | sed -u "s/^\s*/      /"
    return "${PIPESTATUS[0]}"
}
OUT=""
# background "Title" CMD…: runs it with its output in a file, the title and newest line in the list. Its
# warnings become the step's notes
background() {
    local title=$1; shift
    OUT=$(mktemp "$LOG_DIR/cmd.XXXXXX")
    "$@" >"$OUT" 2>&1 </dev/null 8>&- &
    local pid=$! start=$SECONDS i=0 status last=""
    # Ctrl+C stops the command as well: a script's background job ignores SIGINT, so it kept running
    # (dnf, say) after the installer had quit. pkill -P: its children too (sudo → dnf)
    trap 'pkill -TERM -P "$pid" 2>/dev/null; kill -TERM "$pid" 2>/dev/null; rm -f "$OUT"; die "Cancelled during: $title"' INT TERM
    if (( LIVE )); then
        while kill -0 "$pid" 2>/dev/null; do
            # The newest line, without colours or the overwritten part of a progress line
            (( i++ % 5 == 0 )) && last=$(tail -c 600 "$OUT" | tr '\r' '\n' | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | grep -v '^[[:space:]]*$' | tail -n 1)
            DOING=$title DOING_LAST=${last#"${last%%[![:space:]]*}"} DOING_S=$((SECONDS - start)); list_draw
            sleep 0.1
        done
    else DOING=$title; list_draw; fi
    wait "$pid"; status=$?; DOING=""
    trap - INT TERM
    cat "$OUT" >>"$LOG"
    local l
    while IFS= read -r l; do warn "${l#*! }"; done < <(sed 's/\x1b\[[0-9;]*m//g' "$OUT" | grep -E '^ *! ')
    return "$status"
}
# spin "Title" CMD…: runs a long command behind a spinner. On failure, shows its last lines
spin() {
    local title=$1 status out l; shift
    log "\$ $*"
    if (( DRY_RUN )); then dry "$@"; return 0; fi
    background "$title" "$@"; status=$?; out=$OUT
    if (( status == 0 )); then ok "$title"
    else
        err "$title failed (exit $status)"
        while IFS= read -r l; do step_note "  $l"; done < <(grep -v '^[[:space:]]*$' "$out" | tail -n 3)
    fi
    rm -f "$out"
    return "$status"
}

# ── Questions ───────────────────────────────────────────────────────────────
# confirm "Question?" [default: yes|no] [answer when nobody is asked, with -y: the default unless given]
confirm() {
    local question=$1 default=${2:-yes}
    if (( ASSUME_YES || ! INTERACTIVE )); then [[ ${3:-$default} == yes ]]; return; fi
    list_leave
    if use_gum; then
        local flag=--default=true; [[ $default == no ]] && flag=--default=false
        gum confirm "$question" "$flag" --prompt.foreground="$ACCENT_256" \
            --selected.background="$ACCENT_256" --selected.foreground=0
        return
    fi
    local hint='[Y/n]' reply; [[ $default == no ]] && hint='[y/N]'
    printf '%s%s?%s %s %s%s%s ' "    " "$c_acc" "$c_off" "$question" "$c_dim" "$hint" "$c_off"
    read -r reply
    if [[ -z $reply ]]; then [[ $default == yes ]]; else [[ $reply =~ ^[Yy] ]]; fi
}

# choose_many "Header" "label|key|on" …  → prints the chosen keys, one per line.
# Labels mustn't contain commas (gum uses them to list the preselected items).
choose_many() {
    local header=$1; shift
    local -a labels keys states
    local item
    for item in "$@"; do
        labels+=("${item%%|*}"); item=${item#*|}
        keys+=("${item%%|*}"); states+=("${item#*|}")
    done
    local n=${#labels[@]} i
    if (( ASSUME_YES || ! INTERACTIVE )); then
        for ((i = 0; i < n; i++)); do [[ ${states[i]} == on ]] && echo "${keys[i]}"; done
        return 0
    fi
    if use_gum; then
        local selected="" chosen
        for ((i = 0; i < n; i++)); do [[ ${states[i]} == on ]] && selected+="${selected:+,}${labels[i]}"; done
        printf '\n  %s◆%s %s%s%s  %s(space toggles · enter confirms)%s\n' "$c_acc" "$c_off" "$c_bold" "$header" "$c_off" "$c_dim" "$c_off" >&2
        chosen=$(gum choose --no-limit --header "" --selected "$selected" --height $((n + 1)) \
            --cursor "  › " --cursor-prefix "○ " --selected-prefix "● " --unselected-prefix "○ " \
            --cursor.foreground="$ACCENT_256" --selected.foreground="$ACCENT_256" \
            "${labels[@]}") || return 1
        while IFS= read -r item; do
            for ((i = 0; i < n; i++)); do [[ ${labels[i]} == "$item" ]] && echo "${keys[i]}"; done
        done <<<"$chosen"
        return 0
    fi
    # Plain: numbered checklist, type numbers to toggle, Enter to go on
    local reply num
    while true; do
        printf '\n  %s◆%s %s%s%s\n\n' "$c_acc" "$c_off" "$c_bold" "$header" "$c_off" >&2
        for ((i = 0; i < n; i++)); do
            if [[ ${states[i]} == on ]]; then printf '    %s%d  ●%s %s\n' "$c_acc" $((i + 1)) "$c_off" "${labels[i]}" >&2
            else printf '    %s%d  ○ %s%s\n' "$c_dim" $((i + 1)) "${labels[i]}" "$c_off" >&2; fi
        done
        printf '\n    %sNumbers to toggle (e.g. 3 5), or Enter to continue:%s ' "$c_dim" "$c_off" >&2
        read -r reply
        [[ -z $reply ]] && break
        for num in $reply; do
            [[ $num =~ ^[0-9]+$ ]] && (( num >= 1 && num <= n )) || continue
            [[ ${states[num - 1]} == on ]] && states[num - 1]=off || states[num - 1]=on
        done
    done
    for ((i = 0; i < n; i++)); do [[ ${states[i]} == on ]] && echo "${keys[i]}"; done
    return 0
}

# choose_one "Question" "default-key" "label|key" …  → prints the chosen key
choose_one() {
    local question=$1 default=$2; shift 2
    local -a labels keys
    local item i n
    for item in "$@"; do labels+=("${item%%|*}"); keys+=("${item#*|}"); done
    n=${#labels[@]}
    if (( ASSUME_YES || ! INTERACTIVE )); then echo "$default"; return 0; fi
    local def_label="${labels[0]}"
    for ((i = 0; i < n; i++)); do [[ ${keys[i]} == "$default" ]] && def_label=${labels[i]}; done
    if use_gum; then
        printf '\n  %s◆%s %s%s%s\n' "$c_acc" "$c_off" "$c_bold" "$question" "$c_off" >&2
        local chosen
        chosen=$(gum choose --header "" --selected "$def_label" --height $((n + 1)) --cursor "  › " \
            --cursor.foreground="$ACCENT_256" --selected.foreground="$ACCENT_256" "${labels[@]}") || return 1
        for ((i = 0; i < n; i++)); do [[ ${labels[i]} == "$chosen" ]] && echo "${keys[i]}"; done
        return 0
    fi
    printf '\n  %s◆%s %s%s%s\n\n' "$c_acc" "$c_off" "$c_bold" "$question" "$c_off" >&2
    for ((i = 0; i < n; i++)); do
        if [[ ${keys[i]} == "$default" ]]; then printf '    %s%d  ● %s%s  %s(default)%s\n' "$c_acc" $((i + 1)) "${labels[i]}" "$c_off" "$c_dim" "$c_off" >&2
        else printf '    %d  ○ %s\n' $((i + 1)) "${labels[i]}" >&2; fi
    done
    local reply
    printf '\n    %sNumber, or Enter for the default:%s ' "$c_dim" "$c_off" >&2
    read -r reply
    if [[ $reply =~ ^[0-9]+$ ]] && (( reply >= 1 && reply <= n )); then echo "${keys[reply - 1]}"; else echo "$default"; fi
}

# ── The list: one line per part ─────────────────────────────────────────────
STEP_TOTAL=0 STEP_NUM=0 REPORT_FAILED=0 REPORT_TODO=0
declare -a NAMES=() RES_NAME=() RES_STATUS=() RES_MSG=() RES_NOTES=() TODO=() DETAIL=()
CUR_STEP="" NOTES="" DOING="" DOING_LAST="" DOING_S=0
LIVE=0 DRAWN=0 TICK=0 ACTION=""
SPINNER='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
NAME_W=24

# list_start "Installing" "Part" …: every part there will be, in order
list_start() {
    ACTION=$1; shift; NAMES=("$@") STEP_TOTAL=$#
    list_size
    if (( INTERACTIVE && ! DRY_RUN && ROWS >= $# + 9 && COLS >= 50 )); then LIVE=1; trap list_size WINCH; trap 'list_leave' EXIT; fi
    echo
    (( LIVE )) && list_draw
}
list_size() {
    local size; size=$(stty size 2>/dev/null </dev/tty) || size="24 80"
    ROWS=${size% *} COLS=${size#* }; WIDTH=$(( COLS < 82 ? COLS - 4 : 78 ))
}
mark() { # mark STATUS → $MARK
    case $1 in
        done) MARK="$c_ok✓$c_off" ;; skip) MARK="$c_dim✓$c_off" ;; todo) MARK="$c_warn!$c_off" ;;
        fail) MARK="$c_err✗$c_off" ;; none) MARK="$c_dim–$c_off" ;; *) MARK="$c_dim○$c_off" ;;
    esac
}
clip() { CLIPPED=$1; (( ${#1} > $2 )) && CLIPPED="${1:0:$2-1}…"; } # clip "text" N → $CLIPPED (no subshell: runs per frame)
# The frame is put together first and printed in one go. No line may wrap (it's redrawn by line count), so
# text is clipped, and the terminal's own wrapping is off meanwhile. It never grows past the window either
list_draw() {
    (( LIVE )) || { progress_write; return 0; }
    local n=${#RES_STATUS[@]} i f="" lines=0 bar="" w=$((WIDTH - 2)) spare note name
    local filled=$(( STEP_TOTAL ? n * w / STEP_TOTAL : 0 ))
    for ((i = 0; i < w; i++)); do (( i == filled )) && bar+=$c_line; (( i < filled )) && bar+=━ || bar+=─; done
    local counter="$n of $STEP_TOTAL"; printf -v name '%*s' $((w - ${#ACTION})) "$counter"
    f+="  $c_bold$ACTION$c_off$c_dim$name$c_off"$'\e[K\n'"  $c_acc$bar$c_off"$'\e[K\n\e[K\n'; lines=3
    spare=$(( ROWS - STEP_TOTAL - 8 )) # Lines there's room for under the parts
    for ((i = 0; i < STEP_TOTAL; i++)); do
        printf -v name '%-*s' "$NAME_W" "${NAMES[i]}"
        if (( i < n )); then
            mark "${RES_STATUS[i]}"; clip "${RES_MSG[i]}" $((WIDTH - NAME_W - 4))
            f+="  $MARK $name $c_dim$CLIPPED$c_off"$'\e[K\n'; lines=$((lines + 1))
            while IFS= read -r note; do
                [[ -n $note ]] && (( spare > 4 )) || continue
                clip "$note" $((WIDTH - 6)); f+="    $c_line│$c_off $c_dim$CLIPPED$c_off"$'\e[K\n'; lines=$((lines + 1)) spare=$((spare - 1))
            done <<<"${RES_NOTES[i]}"
        elif (( i == n && IN_STEP )); then
            f+="  $c_pink${SPINNER:TICK++%10:1}$c_off $c_bold$name$c_off"
            (( DOING_S > 1 )) && [[ -n $DOING ]] && f+=" $c_dim${DOING_S}s$c_off"
            f+=$'\e[K\n'; lines=$((lines + 1))
            for note in "${DETAIL[@]: -2}" "$DOING" "$DOING_LAST"; do
                [[ -n $note ]] && (( spare > 0 )) || continue
                clip "$note" $((WIDTH - 6)); f+="    $c_line│$c_off $c_dim$CLIPPED$c_off"$'\e[K\n'; lines=$((lines + 1)) spare=$((spare - 1))
            done
        else f+="  $c_dim○ $name$c_off"$'\e[K\n'; lines=$((lines + 1)); fi
    done
    local up=""; (( DRAWN )) && up=$'\e['"${DRAWN}A"
    printf '\e[?25l\e[?7l%s\r%s\e[J\e[?7h' "$up" "$f"
    DRAWN=$lines
}
# Something else needs the screen (a question, a password): take the list away, it's drawn again after
list_leave() {
    (( LIVE && DRAWN )) && printf '\e[%dA\r\e[J' "$DRAWN"
    (( LIVE )) && printf '\e[?25h'
    DRAWN=0
}
step() { # step "Title": the next part starts
    STEP_NUM=$((STEP_NUM + 1)); CUR_STEP=$1 IN_STEP=1 DETAIL=() NOTES="" DOING=""
    [[ -n ${NAMES[STEP_NUM - 1]:-} ]] && CUR_STEP=${NAMES[STEP_NUM - 1]}
    log "==== [$STEP_NUM/$STEP_TOTAL] $CUR_STEP"
    list_draw
}
step_line() { DETAIL+=("$1"); list_draw; } # Only while it runs
step_note() { NOTES+="$1"$'\n'; DETAIL+=("$1"); list_draw; } # Stays under the part
# result done|skip|none|fail|todo "message": how the part went. skip: set up already, none: doesn't apply here
result() {
    RES_NAME+=("$CUR_STEP"); RES_STATUS+=("$1"); RES_MSG+=("$2"); RES_NOTES+=("$NOTES")
    IN_STEP=0
    log "result: $1 $2"
    (( LIVE )) || print_part $(( ${#RES_STATUS[@]} - 1 ))
    list_draw
    return 0 # `… && result done || result fail` would record both
}
print_part() { # A finished part in full: nothing clipped
    local note
    mark "${RES_STATUS[$1]}"
    printf '  %s %-*s %s%s%s\n' "$MARK" "$NAME_W" "${RES_NAME[$1]}" "$c_dim" "${RES_MSG[$1]}" "$c_off"
    while IFS= read -r note; do
        [[ -n $note ]] && printf '%s\n' "$note" | fold -s -w $((WIDTH - 6)) | sed "s/^/    $c_line│$c_off $c_dim/; s/\$/$c_off/"
    done <<<"${RES_NOTES[$1]}"
}
needs_you() { TODO+=("$*"); log "todo: $*"; } # A follow-up for "Needs you"

# Anything that failed or needs you, so far
flagged() { [[ " ${RES_STATUS[*]} " == *" fail "* || " ${RES_STATUS[*]} " == *" todo "* ]] || (( ${#TODO[@]} )); }
report() { # report "Next-steps line" …
    local i
    REPORT_FAILED=0 REPORT_TODO=0
    for i in "${RES_STATUS[@]}"; do
        case $i in fail) REPORT_FAILED=$((REPORT_FAILED + 1)) ;; todo) REPORT_TODO=$((REPORT_TODO + 1)) ;; esac
    done
    if (( LIVE )); then # The finished list, printed for good, in place of the moving one
        list_leave; LIVE=0
        for i in "${!RES_STATUS[@]}"; do print_part "$i"; done
    fi
    local need=$(( REPORT_TODO + ${#TODO[@]} ))
    echo
    if (( REPORT_FAILED )); then printf '  %s✗ %d of %d failed.%s Run it again to retry.\n' "$c_err$c_bold" "$REPORT_FAILED" "${#RES_STATUS[@]}" "$c_off"
    elif (( need )); then printf '  %s! Nearly there%s\n' "$c_warn$c_bold" "$c_off"
    else printf '  %s✓ All set%s\n' "$c_ok$c_bold" "$c_off"; fi
    if (( ${#TODO[@]} )); then
        printf '\n  %sNeeds you%s\n' "$c_bold" "$c_off"
        for i in "${TODO[@]}"; do printf '    %s•%s %s\n' "$c_warn" "$c_off" "$i"; done
    fi
    (( $# )) && { echo; for i in "$@"; do printf '  %s→%s %s\n' "$c_pink" "$c_off" "$i"; done; }
    printf '\n  %sLog: %s%s\n\n' "$c_dim" "${LOG/#$HOME/\~}" "$c_off"
    (( REPORT_FAILED == 0 ))
}
