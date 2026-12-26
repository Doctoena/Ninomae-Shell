#!/usr/bin/env bash
# Starts hypridle (hypr/hyprland/execs.lua at login, services/IdleTimes.qml after a change). Its file is yours, made
# from hypridle.default.conf, and gets the wait for downloads in front of its sleep if it hasn't got it yet.
conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hypridle.conf
# shellcheck disable=SC2088 # hypridle's shell opens the ~
wait="~/.config/quickshell/Ninomae/scripts/idle/after_downloads.sh" # As it's written in the file
[[ -f $conf ]] || cp "${conf%.conf}.default.conf" "$conf"
if ! grep -q after_downloads "$conf"; then
    new=$(sed -E "/^\s*on-timeout\s*=.*suspend/{s#=\s*#= $wait || exit; #;s#\$#\n    on-resume = $wait --cancel#}" "$conf") \
        && [[ $new == *after_downloads* ]] && printf '%s\n' "$new" > "$conf"
fi
if [[ ${1:-} == --restart ]]; then
    pkill -x hypridle
    "$(dirname "$0")/after_downloads.sh" --cancel
    sleep 0.3
fi
[[ ${1:-} == --prepare ]] || exec hypridle
