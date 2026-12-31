#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Check the lock first: a lookup on a locked keyring makes gnome-keyring pop up its own password
# dialog ("The login keyring did not get unlocked…"), e.g. when the shell starts. Locked = try later
# (the lock screen looks again after it unlocks the keyring)
if ! "${SCRIPT_DIR}/is_unlocked.sh" 2>/dev/null; then
    echo 'locked'
    exit 2
fi
# A lookup that fails (the keyring stopped halfway) looks like one that finds nothing, but for what it says on
# stderr. The keys are still in there: try later
errors=$(mktemp)
trap 'rm -f -- "$errors"' EXIT
data=$(secret-tool lookup 'application' 'ninomae-shell' 2>"$errors")
if [[ -z "$data" && -s "$errors" ]]; then
    echo 'failed'
    exit 2
fi
if [[ -z "$data" ]]; then
    echo 'not found'
    exit 1
fi
echo "$data"
