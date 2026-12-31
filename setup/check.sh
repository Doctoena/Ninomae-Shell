#!/usr/bin/env bash
# Every check GitHub runs on a push (.github/workflows/check.yml): scripts, data files, the installer's tests and
# the QML. One that needs a program that isn't here fails and says which.
#   setup/check.sh [lint|data|installer|qml]   (all of them without one)
set -uo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." || exit 1
failed=0
run() { # run "What" command…
    local what=$1 out; shift
    local tool=$1; [[ $tool == each ]] && tool=${2%% *}
    if ! command -v "$tool" >/dev/null; then echo "✗ $what: $tool isn't installed"; failed=1; return; fi
    if out=$("$@" 2>&1); then echo "✓ $what"; else echo "✗ $what"; tail -n 40 <<<"$out" | sed 's/^/    /'; failed=1; fi
}
each() { local cmd=$1 f st=0; shift; for f; do $cmd "$f" >/dev/null || { echo "$f"; st=1; }; done; return $st; }
lint() {
    mapfile -t sh < <(git ls-files '*.sh')
    run "ShellCheck" shellcheck -S warning -x "${sh[@]}"
    run "Python (ruff)" ruff check --no-cache --select F,E9,B .
    run "QML names" qml_names
    run "Scripts can be run" exec_bits
    run "fish" each "fish -n" config/fish/config.fish
}
# Names QML takes for something else, without a word. An id called as a property that's read bare ("status ===
# Image.Ready") takes its place everywhere in the file: it hid the lock screen's wallpaper. A property "onAccent" next
# to an "accent" is read as its signal handler and never gets its value: text on the accent stayed black
qml_names() {
    local bad=0 file name prop
    git grep -nE '^\s*id: (status|source|text|state|visible|enabled|opacity|width|height|parent|hovered|pressed)\b' -- '*.qml' && bad=1
    while IFS=: read -r file name; do
        name=${name##* on}; prop=${name,}
        grep -qE "property \S+ $prop\b" "$file" && { echo "$file: on$name, next to $prop"; bad=1; }
    done < <(git grep -oE 'property \S+ on[A-Z]\w*' -- '*.qml')
    singletons || bad=1
    return $bad
}
# A singleton used without its folder's import: it compiles, and only fails once that line runs (a file moved out of its
# folder left Settings' search finding nothing)
singletons() {
    python3 - <<'PY'
import re, sys
from pathlib import Path
root = Path("config/quickshell/Ninomae")
files = {f: f.read_text() for f in root.rglob("*.qml")}
home = {f.stem: f.parent for f, text in files.items() if re.search(r"^pragma Singleton", text, re.M)}
used = re.compile(r'^[^/*"\n]*?\b(' + "|".join(home) + r")\.[a-zA-Z]", re.M)
bad = False
for f, text in sorted(files.items()):
    imports = set(re.findall(r"^import (qs[\w.]*)", text, re.M))
    names = {n for line in text.splitlines() if used.match(line) for n in re.findall(r"\b(\w+)\.[a-zA-Z]", line.split("//")[0]) if n in home}
    for name in sorted(names):
        module = ".".join(["qs", *home[name].relative_to(root).parts])
        if home[name] != f.parent and module not in imports:
            print(f"{f}: uses {name} without import {module}")
            bad = True
sys.exit(bad)
PY
}
# A script committed without its executable bit gets it from the installer (setup/components/configs.sh), and then
# shows as a change of yours in git
exec_bits() {
    local bad=0 mode file first
    while read -r mode _ _ file; do
        [[ $mode == 100644 ]] || continue
        read -r first <"$file"
        [[ $first == '#!'* ]] && { echo "$file: git update-index --chmod=+x"; bad=1; }
    done < <(git ls-files -s -- 'config/*.sh' 'config/*.py' 'themes/*.sh' 'themes/*.py' 'setup/*.sh' 'setup/*.py')
    return $bad
}
data() {
    mapfile -t json < <(git ls-files 'config/*.json' 'themes/*.json')
    run "JSON" each "jq -e ." "${json[@]}"
    mapfile -t lua < <(git ls-files '*.lua' ':!config/matugen/templates') # Templates aren't Lua yet
    run "Lua" each "luac -p" "${lua[@]}"
    run "Whitespace" git diff --check "$(git hash-object -t tree /dev/null)" HEAD -- '*.sh' '*.py' '*.qml' setup install.sh
}
installer() { run "Installer tests" setup/test.sh; }
qml() { run "QML compiles" setup/check-qml.sh; }
case ${1:-all} in
    all) lint; data; installer; qml ;;
    lint|data|installer|qml) "$1" ;;
    *) echo "Usage: setup/check.sh [lint|data|installer|qml]"; exit 2 ;;
esac
exit $failed
