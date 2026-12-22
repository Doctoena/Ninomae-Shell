#!/usr/bin/env bash
# sudo's askpass for an update started from Settings: the running shell asks for the password (PolkitService's
# "password" IPC, the same drawer as any other prompt) and answers through a pipe only you can open. It's printed
# for sudo and kept nowhere.
dir=$(mktemp -d "${XDG_RUNTIME_DIR:?}/ninomae-askpass.XXXXXXXX") || exit 1
trap 'rm -rf "$dir"' EXIT
mkfifo -m 600 "$dir/answer" && exec 3<>"$dir/answer" || exit 1
unanswered=0
while (( unanswered < 5 )); do
    # Said again every few seconds: the shell may have reloaded since, which takes the prompt away
    if qs -c Ninomae ipc call password askFrom "${dir##*.}" update "Install the update" "It needs your password for system files" "" >/dev/null 2>&1
    then unanswered=0; else unanswered=$((unanswered + 1)); fi
    if IFS= read -r -t 3 -u 3 answer; then
        [[ $answer == =* ]] || exit 1 # Cancelled
        printf '%s\n' "${answer#=}"; exit 0
    fi
done
exit 1 # No shell to ask
