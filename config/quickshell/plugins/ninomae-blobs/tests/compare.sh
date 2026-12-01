#!/usr/bin/env bash
# Has the plugin's picture changed? Builds it as it is here and as it was at a commit, draws every scene in scenes.qml
# with both (mid-slide too, at several scales) and compares them.
#   compare.sh [COMMIT] [--out DIR]   (default HEAD; the pictures stay in DIR, with a picture of each difference)
#   compare.sh [COMMIT] --bench       how long a drawer's slide takes the GPU, before and after
# It draws into memory with software GL: nothing shows, and the GPU isn't used (except by --bench). It does need a
# Wayland session, for the GL context, and Pillow (the shell's Python environment has it).
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
plugin="$(dirname "$here")"
commit=HEAD bench=0 out=""
while (( $# )); do
    case $1 in --bench) bench=1 ;; --out) out=$2; shift ;; *) commit=$1 ;; esac
    shift
done
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
[[ -n $out ]] || out="$work/out"
mkdir -p "$out"
build() { # build SOURCE DIR
    cmake -S "$1" -B "$2" -G Ninja -DCMAKE_BUILD_TYPE=Release >"$work/log" 2>&1 && cmake --build "$2" >>"$work/log" 2>&1 \
        || { tail -n 25 "$work/log"; exit 2; }
}
mkdir "$work/src"
git -C "$plugin" archive "$commit" . | tar -x -C "$work/src"
build "$work/src" "$work/before"; build "$plugin" "$work/after"; build "$here" "$work/render"
draw() { # draw before|after ARGS…
    local gl=(LIBGL_ALWAYS_SOFTWARE=1) which=$1; shift
    (( bench )) && gl=()
    env "${gl[@]}" QT_QPA_PLATFORM=wayland QML_IMPORT_PATH="$work/$which/qml" timeout -k 5 300 "$work/render/render" "$@"
}
if (( bench )); then
    for which in before after before after; do echo "$which"; draw "$which" "$work" --bench --scale 2; done
    exit 0
fi
python="$HOME/.local/state/quickshell/.venv/bin/python"; [[ -x $python ]] || python=python3
failed=0
for scale in 1 1.25 1.5 2; do
    for which in before after; do
        mkdir -p "$out/$scale/$which"; draw "$which" "$out/$scale/$which" --scale "$scale" >"$out/$scale/$which.txt" 2>"$work/log" || { tail -n 5 "$work/log"; exit 2; }
    done
    cmp -s "$out/$scale"/{before,after}.txt || { echo "The jelly comes to rest differently at $scale"; failed=1; }
    "$python" - "$out/$scale" "$scale" <<'P' || failed=1
import glob, os, sys
from PIL import Image, ImageChops
folder, scale = sys.argv[1:]
pictures = sorted(glob.glob(folder + "/before/*.png"))
bad = []
for path in pictures:
    name = os.path.basename(path)
    other = f"{folder}/after/{name}"
    if not os.path.exists(other):
        bad.append((name, "missing"))
        continue
    diff = ImageChops.difference(Image.open(path).convert("RGB"), Image.open(other).convert("RGB"))
    over = [channel.point(lambda v: 255 if v > 2 else 0) for channel in diff.split()] # Rounding is 1 or 2
    mask = ImageChops.lighter(ImageChops.lighter(over[0], over[1]), over[2])
    count = mask.histogram()[255]
    if count:
        bad.append((name, f"{count} pixels"))
        mask.save(f"{folder}/{name}")
print(f"{scale}x: {len(pictures)} pictures, {len(bad)} changed")
for name, what in bad[:8]:
    print("  ", name, what)
sys.exit(not pictures or bool(bad))
P
done
(( failed )) && echo "Changed" || echo "The same"
exit $failed
