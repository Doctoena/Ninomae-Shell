#!/usr/bin/env bash
# hypridle runs this before the PC sleeps: it returns once nothing downloads in Steam (at once when nothing does, or
# with "Wait for downloads" off in Settings → Lock & power).
#   --cancel   you're back: the sleep that was waiting is off (it fails, and hypridle's line stops there)
here=$(dirname "$(realpath "$0")")
pidfile=${XDG_RUNTIME_DIR:-/tmp}/ninomae-sleep-waits.pid
if [[ ${1:-} == --cancel ]]; then
    pid=$(cat "$pidfile" 2>/dev/null)
    [[ $pid =~ ^[0-9]+$ ]] && grep -qa after_downloads "/proc/$pid/cmdline" 2>/dev/null && kill "$pid"
    rm -f "$pidfile"
    exit 0
fi
[[ $(jq -r '.power.awakeForDownloads' "${XDG_CONFIG_HOME:-$HOME/.config}/ninomae-shell/config.json" 2>/dev/null) == false ]] && exit 0
downloading() {
    python3 -I "$here/../game-launcher/steam_downloads.py" 2>/dev/null \
        | jq -e 'any(.items[]?; .state == "downloading")' >/dev/null 2>&1
}
downloading || exit 0
echo $$ > "$pidfile"
trap 'exit 1' TERM
quiet=0 # Two quiet looks in a row: between two games Steam has a moment with nothing downloading
while (( quiet < 2 )); do
    sleep "${NINOMAE_SLEEP_CHECK:-60}" & wait $!
    if downloading; then quiet=0; else quiet=$((quiet + 1)); fi
done
rm -f "$pidfile"
