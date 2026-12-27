#!/usr/bin/env bash
# Clipboard history's store step (run by `wl-paste --watch` for each copy, the copy on stdin).
# Skips copies made from a password manager: cliphist already leaves out ones marked secret
# (x-kde-passwordManagerHint, passed on as CLIPBOARD_STATE=sensitive), but Bitwarden's desktop app
# doesn't mark what it copies, so its passwords were kept in the history on disk.
# Pasting is unaffected: only the history skips them.
class="$(hyprctl activewindow -j 2>/dev/null | jq -r '.class // empty' 2>/dev/null)"
case "${class,,}" in
    bitwarden | org.keepassxc.keepassxc | 1password)
        cat >/dev/null # Take the copy, so wl-paste doesn't see a broken pipe
        exit 0
        ;;
esac
# One at a time, and never while cliphist_compact.sh is swapping the database
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/cliphist.lock"
flock 9
# How many it keeps: Settings → Search
keep="$(jq -r '.search.clipboard.keep // 300' "${XDG_CONFIG_HOME:-$HOME/.config}/ninomae-shell/config.json" 2>/dev/null)"
[[ $keep =~ ^[1-9][0-9]*$ ]] || keep=300
newest() { cliphist list 2>/dev/null | head -n 1 | cut -f1; }
before="$(newest)"
cliphist -max-items "$keep" store || exit
# When it was copied, for the search: cliphist doesn't keep that. Its number and the time, nothing of what it is
times="${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/times" id="$(newest)"
if [[ -n $id && $id != "$before" ]]; then
    printf '%s\t%s\n' "$id" "$(date +%s)" >>"$times"
    if (( $(wc -l <"$times") > keep * 2 )); then # Only as many as there are copies
        tail -n "$keep" "$times" >"$times.new" && mv -f "$times.new" "$times"
    fi
fi
# Images are capped separately: a few 3-4 MB photos had made up 77 MB of a 106 MB history.
# The newest 40 stay (~17 MB); text entries have the whole limit
cliphist list | grep -P '^\d+\t\[\[ binary data' | tail -n +41 | cliphist delete
# The database file never shrinks on its own: rebuild it if it's grown well past that
db="${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/db"
if (( $(stat -c %s "$db" 2>/dev/null || echo 0) > 64 * 1024 * 1024 )); then
    flock -u 9
    setsid -f "$(dirname "$0")/cliphist_compact.sh" >/dev/null 2>&1
fi
