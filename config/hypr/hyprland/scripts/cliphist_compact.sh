#!/usr/bin/env bash
# Rebuilds the clipboard history database so it takes only the space its entries need.
# cliphist's database file never shrinks: deleted entries (the cap on how many, the image cap in
# cliphist_store.sh) leave free pages behind, and it had grown to ~106 MB holding ~17 MB.
# Copies the entries oldest first into a new file, then swaps it in. Entry numbers change, so the times they were
# copied (cliphist_store.sh) move to the new ones, and the shell's decoded previews (keyed by number) are cleared.
# Usage: cliphist_compact.sh [db path]   (default: cliphist's own)
set -euo pipefail
db="${1:-${XDG_CACHE_HOME:-$HOME/.cache}/cliphist/db}"
[[ -f $db ]] || exit 0
new="$db.compact.$$"
trap 'rm -f "$new"' EXIT

# Holds the store script's lock: a copy made meanwhile waits instead of going to the old file
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/cliphist.lock"
flock 9

# As many as cliphist_store.sh keeps, so none are lost here
keep="$(jq -r '.search.clipboard.keep // 300' "${XDG_CONFIG_HOME:-$HOME/.config}/ninomae-shell/config.json" 2>/dev/null)"
[[ $keep =~ ^[1-9][0-9]*$ ]] || keep=300
cliphist -db-path "$db" list | cut -f1 | tac | while read -r id; do
    printf '%s\t\n' "$id" | cliphist -db-path "$db" decode | cliphist -db-path "$new" -max-items "$keep" store
done
before=$(stat -c %s "$db"); after=$(stat -c %s "$new")
times="${db%/*}/times"
if [[ -f $times ]]; then # The same entries in the same order, so each old number goes with a new one
    paste <(cliphist -db-path "$db" list | cut -f1) <(cliphist -db-path "$new" list | cut -f1) |
        awk -F'\t' 'NR == FNR { at[$1] = $2; next } $1 == "" || $2 == "" { bad = 1 } $1 in at { out = $2 "\t" at[$1] "\n" out } END { if (!bad) printf "%s", out }' "$times" - >"$times.new"
    mv -f "$times.new" "$times"
fi
mv -f "$new" "$db"
rm -rf "${XDG_RUNTIME_DIR:-/tmp}"/quickshell/media/cliphist/* 2>/dev/null || true
echo "cliphist: $((before / 1024 / 1024)) MB -> $((after / 1024 / 1024)) MB"
