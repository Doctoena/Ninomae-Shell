#!/usr/bin/env bash
# A region recording finished (modules/regionSelector/RegionRecorder.qml): a notification to open it, show it in its
# folder or delete it.  recorded.sh <file.mp4>
set -uo pipefail
file=$1
args=(-a Screenshot -i video-x-generic --action=open=Open --action=show="Show in folder" --action=delete=Delete
      -h "string:omarchy-exec-argv:$(jq -cn --arg f "$file" '["xdg-open", $f]')")
# Waits for a button; gives up after a while so unanswered notifications don't pile up processes
case "$(timeout 30m notify-send "${args[@]}" --wait "Recording saved" "${file/#$HOME/\~}")" in
    open) xdg-open "$file" ;;
    show) xdg-open "$(dirname -- "$file")" ;;
    delete) rm -f -- "$file" ;;
esac
