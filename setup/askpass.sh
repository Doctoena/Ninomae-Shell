#!/usr/bin/env bash
# sudo's askpass for an update started from Settings: the running shell asks for the password (PolkitService's
# "password" IPC, the same drawer as any other prompt) and answers through a pipe only you can open. It's printed
# for sudo and kept nowhere.
dir=$(mktemp -d "${XDG_RUNTIME_DIR:?}/ninomae-askpass.XXXXXXXX") || exit 1
trap 'rm -rf "$dir"' EXIT
mkfifo -m 600 "$dir/answer" && exec 3<>"$dir/answer" || exit 1
unanswered=0
call=(askFrom "${dir##*.}" update "Install the update" "It needs your password for system files" "")
while (( unanswered < 5 )); do
    # Said again every few seconds: the shell may have reloaded since, which takes the prompt away. A shell started
    # before the update pulled may not know askFrom yet (git's new files don't reload it): then plain ask, for good.
    # qs exits 0 on "Function not found", so its words are checked too.
    said=$(qs -c Ninomae ipc call password "${call[@]}" 2>&1)
    if [[ $? -ne 0 || $said == *"not found"* ]]; then
        if [[ ${call[0]} == askFrom ]]; then call=(ask "${dir##*.}" "Install the update"); continue; fi
        unanswered=$((unanswered + 1))
    else unanswered=0; fi
    if IFS= read -r -t 3 -u 3 answer; then
        [[ $answer == =* ]] || exit 1 # Cancelled
        printf '%s\n' "${answer#=}"; exit 0
    fi
done
exit 1 # No shell to ask
