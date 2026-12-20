# shellcheck shell=bash
# shellcheck disable=SC2154 # The colours are lib.sh's
# ─────────────────────────────────────────────────────────────────────────────
#  What's new, sourced by install.sh: what an update brought, from the commit titles ("Calendar: a week view"),
#  by the part before the colon. A line each after an update, all of it with --news (`ninomae news`).
#  The range is kept in $NEWS ("from to"): the last update's, until another brings something.
# ─────────────────────────────────────────────────────────────────────────────

NEWS="${XDG_STATE_HOME:-$HOME/.local/state}/ninomae-install/news"
NEWS_LINES=10 # Parts named after an update, the rest counted

news_git() { git -C "$DOTFILES" "$@" 2>/dev/null; }
news_has() { [[ -n $1 ]] && news_git merge-base --is-ancestor "$1" HEAD; } # A commit this history has

# After the pull: what's new goes from where the last update left off (so changes pulled by hand count too),
# else from before this pull. Succeeds when there's something new
news_mark() { # news_mark yes|no: whether this run pulled anything
    local from="" to="" head
    head=$(news_git rev-parse HEAD) || return 1
    [[ -f $NEWS ]] && read -r _ to <"$NEWS"
    if news_has "$to"; then from=$to
    elif [[ $1 == yes ]]; then from=$(news_git rev-parse -q --verify ORIG_HEAD); news_has "$from" || from=$head
    else from=$head; fi
    [[ $from == "$head" && $to == "$head" ]] && return 1 # Nothing since: the last news stays
    (( DRY_RUN )) && return 1
    mkdir -p "$(dirname "$NEWS")" && echo "$from $head" >"$NEWS"
    [[ $from != "$head" ]]
}

# news_show short|all: the changes of the last update, newest first
news_show() {
    local from="" to="" title part what key n=0 more=0 since i
    local -a parts=() texts=()
    local -A seen=() count=()
    [[ -f $NEWS ]] && read -r from to <"$NEWS"
    if ! news_has "$from" || ! news_has "$to" || [[ $from == "$to" ]]; then
        [[ $1 == all ]] && info "Nothing yet: it's filled in by the next update that brings something"
        return 0
    fi
    while IFS= read -r title; do
        if [[ $title =~ ^([^:]{1,24}):\ (.+)$ ]]; then part=${BASH_REMATCH[1]} what=${BASH_REMATCH[2]}
        else part="Also" what=$title; fi
        [[ ${part,,} == readme ]] && continue # Nothing on your computer
        n=$((n + 1)) key=${part,,}
        if [[ -z ${seen[$key]:-} ]]; then seen[$key]=1; parts+=("$part"); fi
        count[$key]=$(( ${count[$key]:-0} + 1 ))
        texts+=("$key|$what")
    done < <(news_git log --no-merges --format=%s "$from..$to")
    (( n )) || return 0
    # The changes without a part of their own go last
    for i in "${!parts[@]}"; do [[ ${parts[i]} == Also ]] && { unset "parts[i]"; parts+=("Also"); break; }; done
    since=$(news_git log -1 --format=%cd --date=format:'%-d %B' "$from")
    printf '\n  %s◆%s %sWhat'\''s new%s  %s%s since %s%s\n\n' "$c_acc" "$c_off" "$c_bold" "$c_off" "$c_dim" \
        "$( (( n == 1 )) && echo '1 change' || echo "$n changes")" "$since" "$c_off"
    local shown=0 left text label rest
    for part in "${parts[@]}"; do
        key=${part,,}
        if [[ $1 == short ]] && (( shown == NEWS_LINES )); then more=1; break; fi
        shown=$((shown + 1)) label=$part left=${count[$key]}
        for text in "${texts[@]}"; do
            [[ $text == "$key|"* ]] || continue
            text=${text#*|} text=${text^} left=$((left - 1)) rest=""
            if [[ $1 == short ]]; then
                (( left )) && rest=" +$left" more=1
                printf '  %s%-*s%s %s%s%s%s\n' "$c_pink" "$NAME_W" "$label" "$c_off" "$(fit "$text" $((WIDTH - NAME_W - ${#rest})))" "$c_dim" "$rest" "$c_off"
                break
            fi
            while IFS= read -r text; do
                printf '  %s%-*s%s %s\n' "$c_pink" "$NAME_W" "$label" "$c_off" "${text%" "}"; label=""
            done < <(fold -s -w $((WIDTH - NAME_W)) <<<"$text")
        done
    done
    (( more )) && printf '\n  %s→%s All of it: %sninomae news%s\n' "$c_pink" "$c_off" "$c_bold" "$c_off"
    [[ $1 == short ]] || echo
    return 0
}
