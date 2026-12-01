#!/usr/bin/env bash
# Compiles every QML file of the shell without opening anything: a copy in a temporary folder, with Qt's offscreen
# platform and a throwaway home. Needs quickshell and the Qt modules, no Hyprland and no session.
#   setup/check-qml.sh
# PanelWindow and the layer-shell, lock and screencopy types need a compositor. With Sway installed (as on GitHub)
# it starts a headless one; `--session` uses yours (files are only compiled, nothing opens). With neither they're
# allowed to fail, and a mistake in the files that use them can go unseen. The Ninomae plugins may be missing.
set -uo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
src="$repo/config/quickshell/Ninomae"
tmp=$(mktemp -d); comp=""
trap '[[ -n $comp ]] && kill "$comp" 2>/dev/null; rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/.config" "$tmp/run"; chmod 700 "$tmp/run"
cp -r "$repo/config/ninomae-shell" "$tmp/home/.config/"
cp -r "$src" "$tmp/shell"
platform=offscreen display=() run="$tmp/run"
if [[ ${1:-} == --session ]]; then
    platform=wayland run=$XDG_RUNTIME_DIR display=("WAYLAND_DISPLAY=$WAYLAND_DISPLAY")
elif command -v sway >/dev/null; then
    # A copy: Fedora's has a file capability (real-time scheduling), and a container that lacks it won't run it
    cp "$(command -v sway)" "$tmp/sway"
    env -i HOME="$tmp/home" PATH=/usr/bin XDG_RUNTIME_DIR="$run" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
        WLR_RENDERER=pixman "$tmp/sway" -c /dev/null >"$tmp/sway.log" 2>&1 &
    comp=$!
    for _ in $(seq 50); do sock=$(find "$run" -name 'wayland-[0-9]' -printf '%f' -quit); [[ -n $sock ]] && break; sleep 0.2; done
    if [[ -z $sock ]]; then echo "Sway didn't start:"; tail -n 15 "$tmp/sway.log"; exit 1; fi
    platform=wayland display=("WAYLAND_DISPLAY=$sock")
fi
cat >"$tmp/shell/services/Idle.qml" <<'Q'
pragma Singleton
import QtQuick
import Quickshell
Singleton { property bool inhibit: false; function toggleInhibit() {} }
Q
cd "$tmp/shell" || exit 1
{
    printf 'import QtQuick\nimport Quickshell\n'
    find modules -name '*.qml' -printf '%h\n' | sort -u | tr / . | sed 's/^/import qs./'
    printf 'Item { Component.onCompleted: {\n  const files = ['
    find modules -name '*.qml' | sort | sed 's/.*/"&",/'
    for f in settings welcome killDialog ReloadPopup; do printf '"%s.qml",\n' "$f"; done
    printf '];\n const compositor = %s;\n' "$([[ $platform == wayland ]] && echo true || echo false)"
    cat <<'Q'

  let bad = 0, allowed = 0;
  const plugins = /module "Ninomae\.(Blobs|Particles)" is not installed|Type .* unavailable/;
  const fine = compositor ? plugins : /No PanelWindow backend|PanelWindow|backend|WlSession|Wlr|Screencopy|module "Ninomae\.(Blobs|Particles)" is not installed|Type .* unavailable/;
  for (const f of files) {
    const c = Qt.createComponent(Quickshell.shellPath(f));
    if (c.status !== Component.Error) continue;
    const lines = c.errorString().split("\n").map(l => l.trim()).filter(l => l !== "");
    const real = lines.filter(l => !fine.test(l));
    if (real.length > 0) { bad++; console.warn("BAD", f, real.join(" | ")); } else allowed++;
  }
  console.warn("CHECKED", files.length, "files,", bad, "bad,", allowed, compositor ? "need a plugin" : "need a compositor or a plugin");
  }
  Timer { running: true; interval: 300; onTriggered: Qt.quit() } // Quit before it has loaded goes unheard
}
Q
} >shell.qml
out=$(env -i HOME="$tmp/home" USER="${USER:-ci}" PATH=/usr/bin LANG=C.UTF-8 XDG_RUNTIME_DIR="$run" "${display[@]}" NINOMAE_SETTINGS_APP=1 \
    QT_QPA_PLATFORM=$platform timeout -k 5 120 qs -n -p "$tmp/shell" 2>&1 | sed 's/\x1b\[[0-9;]*m//g')
grep -E 'BAD |CHECKED ' <<<"$out" | sed 's/.*: \(BAD\|CHECKED\)/\1/'
if grep -qE 'CHECKED [1-9][0-9]* files, 0 bad' <<<"$out"; then exit 0; fi
grep -q CHECKED <<<"$out" || { echo "It didn't get as far as checking:"; tail -n 25 <<<"$out"; }
exit 1
