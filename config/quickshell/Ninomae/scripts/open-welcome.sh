#!/usr/bin/env bash
# Opens setup (the welcome window), from Settings → About or `ninomae setup`. Already open: nothing happens
exec qs -n -d -p "$(realpath "$(dirname "$(realpath "$0")")/../welcome.qml")"
