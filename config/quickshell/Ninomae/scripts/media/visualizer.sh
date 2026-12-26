#!/usr/bin/env bash
# The player's visualizers (services/AudioBars.qml): cava on a capture of its own, which hears nothing until the shell links
# an app's stream to it (never the microphone: --target 0 keeps PipeWire from picking something for it). Told to stop,
# or either one ending, both go: cava alone never notices its sound ending.
# "Monitor": level meters' category, so mixers don't list it as an app recording.
exec {sound}< <(exec pw-record --target 0 --media-category Monitor --rate 44100 --channels 2 --format s16 --latency 20ms \
    -P '{ node.name = ninomae-visualizer }' --raw - 2>/dev/null)
capture=$!
cava -p "$(dirname -- "${BASH_SOURCE[0]}")/visualizer.conf" <&"$sound" &
bars=$!
exec {sound}<&-
trap 'kill "$capture" "$bars" 2>/dev/null' EXIT
trap 'exit 0' TERM INT HUP
wait -n "$capture" "$bars"
