#!/usr/bin/env bash
# Tests the installer by running it for real in a sandbox: an empty home, no network, the system read-only,
# and stand-ins for sudo, dnf, rpm and the rest. Nothing outside the sandbox can be changed.
#   setup/test.sh            (needs bubblewrap and git)
# shellcheck disable=SC2034 # Set for lib.sh and the components, sourced in the tests
set -uo pipefail
if [[ -z ${IN_SANDBOX:-} ]]; then
    repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
    exec bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run --tmpfs /home --dir "$HOME" \
        --ro-bind "$repo" /tmp/src --unshare-all --die-with-parent --new-session --clearenv \
        --setenv HOME "$HOME" --setenv USER "$USER" --setenv PATH /usr/bin:/usr/sbin --setenv IN_SANDBOX 1 \
        --setenv LANG C.UTF-8 --chdir "$HOME" bash /tmp/src/setup/test.sh
fi

# It empties $HOME between tests: only ever the sandbox's own, whatever the environment says
[[ "$(stat -fc %T /home)" == tmpfs && ! -w /usr && -d /tmp/src && ! -w /tmp/src && ! -e /run/user ]] || { echo "Not in the sandbox"; exit 1; }

S=$HOME/Ninomae-Shell BIN=/tmp/bin CALLS=/tmp/calls
mkdir -p $BIN; export PATH=$BIN:$PATH
git config --global user.email t@t; git config --global maintenance.auto false; git config --global gc.auto 0; git config --global user.name t; git config --global init.defaultBranch main
git config --global safe.directory '*'
stub() { printf '#!/bin/bash\necho "%s $*" >>%s\n%s\n' "$1" "$CALLS" "$2" >"$BIN/$1"; chmod +x "$BIN/$1"; }
for c in hyprctl systemctl fc-cache xdg-mime chsh gsettings matugen setsid; do stub $c 'exit 0'; done
stub pgrep 'exit 1'
stub cmake 'exit 1' # Not a real build
export PIP_RETRIES=0 PIP_TIMEOUT=1 # No network to wait for
stub sudo '[[ $1 == -A ]] && shift; [[ $1 == -v || $1 == -n ]] && exit 0; "$@"'
# dnf: installs by listing names in /tmp/rpms, all or nothing (as the real one), unless --skip-unavailable. /tmp/nopkg can't be had
stub dnf 'case $1 in
repolist) exit 0 ;; copr) [[ $2 == list ]] && cat /tmp/copr 2>/dev/null; [[ $2 == enable ]] && echo "x/lionheartp/Hyprland" >>/tmp/copr; exit 0 ;;
install) shift; skip=0; n=(); for a; do [[ $a == --skip-unavailable ]] && skip=1; [[ $a != -* && $a != terra,* ]] && n+=("$a"); done
  for a in "${n[@]}"; do if grep -qxF "$a" /tmp/nopkg 2>/dev/null; then (( skip )) || exit 1; else ok+=("$a"); fi; done
  printf "%s\n" "${ok[@]}" >>/tmp/rpms ;; esac'
stub rpm '[[ $1 == -E ]] && { echo 44; exit; }
st=0; for a; do case $a in -q|--qf|"") ;; %*) ;; *) grep -qxF "$a" /tmp/rpms 2>/dev/null || { echo "package $a is not installed"; st=1; } ;; esac; done; exit $st'

fails=0
t() { printf '\n%s\n' "$1"; }
check() { # check "what" command…
    local what=$1; shift
    if "$@" >/dev/null 2>&1; then printf '  ok    %s\n' "$what"
    else printf '  FAIL  %s\n' "$what"; fails=$((fails + 1)); tail -n 12 /tmp/out 2>/dev/null | sed 's/^/        | /'; fi
}
not() { ! "$@"; }
inst() { timeout 90 bash "$S/install.sh" "$@" >/tmp/out 2>&1 </dev/null; STATUS=$?; (( STATUS == 124 )) && echo "timed out" >>/tmp/out; }
out() { sed 's/\x1b\[[0-9;]*m//g' /tmp/out | grep -qE "$1"; }
fresh() { # An empty home and a clone of an origin made from these files
    cd /tmp || exit 1; rm -rf /tmp/origin /tmp/rpms /tmp/copr /tmp/nopkg "$CALLS"; find "$HOME" -mindepth 1 -delete; cd "$HOME" || exit 1; [[ ! -e /tmp/origin ]] || { echo "leftovers"; exit 1; }
    git config --global user.email t@t; git config --global maintenance.auto false; git config --global gc.auto 0; git config --global user.name t; git config --global safe.directory '*'
    mkdir /tmp/origin
    tar -C /tmp/src --exclude=.git --exclude=assets/wallpapers --exclude=assets/fonts -cf - . | tar -C /tmp/origin -xf -
    mkdir -p /tmp/origin/assets/{wallpapers,fonts}; touch /tmp/origin/assets/wallpapers/purpgirl.png /tmp/origin/assets/fonts/f
    rm -f /tmp/origin/config/ninomae-shell/config.json /tmp/origin/config/hypr/hyprland/keyboard.lua
    # The wallpaper script only records how it was called, and makes the colour files
    cat >/tmp/origin/config/quickshell/Ninomae/scripts/colors/switchwall.sh <<'E'
#!/bin/bash
echo "switchwall $*" >>/tmp/calls
g=$HOME/.local/state/quickshell/user/generated; mkdir -p $g/terminal; touch $g/material_colors.scss $g/terminal/{sequences.txt,kitty-colors.conf}
E
    git -C /tmp/origin init -q -b main
    git -C /tmp/origin add -A && git -C /tmp/origin commit -qm one && git clone -q /tmp/origin "$S"
}
hit() { grep -qE -- "$1" $CALLS; }

t "Configs on a fresh home"
fresh; mkdir -p ~/.config/kitty; echo mine >~/.config/kitty/kitty.conf
inst -y --only configs
check "succeeds" test $STATUS -eq 0
check "links kitty" test -L ~/.config/kitty
check "backs up what was there" grep -q mine ~/.dotfiles-backup-*/.config/kitty/kitty.conf
check "makes config.json" test -f "$S/config/ninomae-shell/config.json"
check "nothing else runs" not out "Packages"
inst -y --only configs
check "a second run skips it" out "already set up"
inst -y --only configs --redo
check "--redo doesn't skip it" not out "already set up"

t "Uninstall"
inst --uninstall -y
check "removes the link" not test -L ~/.config/kitty
check "no step is reported twice" test "$(sed 's/\x1b\[[0-9;]*m//g' /tmp/out | grep -c "^  . Login shell ")" -eq 1
check "puts the backup back" grep -q mine ~/.config/kitty/kitty.conf

t "Your wallpaper"
fresh; inst -y --only configs; : >$CALLS
(. /tmp/src/setup/lib.sh; DOTFILES=$S DRY_RUN=0 ASSUME_YES=1 REDO=1; . "$S/setup/common.sh"; . "$S/setup/components/shell.sh"; make_colours) >/tmp/out 2>&1
check "first run is dark" hit "switchwall --noswitch --mode dark"
touch ~/mine.png; sed -i 's|"wallpaperPath": ".*"|"wallpaperPath": "~/mine.png"|' "$S/config/ninomae-shell/config.json"; : >$CALLS
(. /tmp/src/setup/lib.sh; DOTFILES=$S DRY_RUN=0 ASSUME_YES=1 REDO=1; . "$S/setup/common.sh"; . "$S/setup/components/shell.sh"; make_colours) >/tmp/out 2>&1
check "then yours is kept" out "Colours from mine.png"
check "and so is the mode" not hit "--mode"

t "After a new Fedora"
fresh; V=~/.local/state/quickshell/.venv
python3 -m venv --without-pip "$V"; touch "$V/old" # As a new Python finds it: it starts, without pip
(. /tmp/src/setup/lib.sh; DOTFILES=$S DRY_RUN=0 ASSUME_YES=1 REDO=1; . "$S/setup/common.sh"; . "$S/setup/components/shell.sh"; python_env) >/tmp/out 2>&1
check "the Python environment is made again" "$V/bin/python" -m pip --version
check "with nothing of the old one" not test -e "$V/old"
openssl() { (. /tmp/src/setup/lib.sh; DOTFILES=$S DRY_RUN=0 ASSUME_YES=1 REDO=1; . "$S/setup/common.sh"; . "$S/setup/components/steam.sh"; millennium_openssl) >/tmp/out 2>&1; }
stub ldd 'echo "libcrypto.so.3 => /lib64/libcrypto.so.3 (0x1)"'; : >$CALLS; openssl
check "OpenSSL 3 is left alone when it's there" not hit "dnf install"
stub ldd 'echo "libcrypto.so.3 => not found"'; openssl
check "and put in when Millennium misses it" grep -qx openssl3-libs /tmp/rpms
rm $BIN/ldd

t "Interrupted"
fresh; U=~/.local/state/ninomae-install/unfinished; echo cava >/tmp/nopkg
inst -y --only packages,configs
check "remembers what failed, and only that" grep -qx packages $U
rm /tmp/nopkg; inst -y --only packages
check "forgets it once it is done" test ! -e $U

t "Packages"
fresh; echo cava >/tmp/nopkg; inst -y --only packages
check "one that can't be had doesn't cost the rest" grep -qx hyprland /tmp/rpms
check "it's named" out "Not installed: cava"
check "and the run fails" test $STATUS -ne 0
rm /tmp/nopkg; inst -y --only packages
check "the next run puts it in" grep -qx cava /tmp/rpms
echo xdg-desktop-portal-kde >>/tmp/rpms; : >$CALLS; inst -y --only packages --redo
check "-y doesn't remove the KDE portal" not hit "dnf remove"

t "Update"
fresh; inst -y --only configs
echo new >/tmp/origin/config/new; sed -i 's|^LINKS=(|&\n    ".config/new\|config/new"|' /tmp/origin/setup/common.sh
git -C /tmp/origin add -A; git -C /tmp/origin commit -qm two; : >$CALLS; rm -f /tmp/copr
echo '{"mine": 1}' >"$S/config/ninomae-shell/config.json"
inst --update -y
check "a link the pull added is made by the same update" test -L ~/.config/new
check "your settings are kept" grep -q mine "$S/config/ninomae-shell/config.json"
check "missing repositories are enabled" hit "dnf copr enable"
check "one log for the run" test "$(grep -l 'git pull' ~/.cache/ninomae-install/*.log | wc -l)" -eq 1
check "every step is in the summary" out "App themes +[A-Z]"
for m in "Calendar: a week view" "Calendar: undo" "README: pictures" "Bar: a clock"; do git -C /tmp/origin commit -q --allow-empty -m "$m"; done
inst --update -y
check "what's new, without the README's" out "What's new +3 changes since"
check "a line for each part, the newest change on it" out "Calendar +Undo \\+1"
inst --update -y
check "nothing new, nothing said" not out "What's new"
rm -f "$HOME/.local/state/ninomae-install/news"
git -C /tmp/origin commit -q --allow-empty -m "Dock: first time"; inst --update -y
check "works on the first update that has it" out "What's new +1 change since"
git -C /tmp/origin commit -q --allow-empty -m "Calendar: a year view"; git -C /tmp/origin commit -q --allow-empty -m "Calendar: undo"; inst --update -y
inst --news
check "all of it, asked for later" out "^ +A year view"
git -C /tmp/origin commit -q --allow-empty -m "Sidebar: by hand"; git -C "$S" pull -q; inst --update -y
check "pulled by hand counts too" out "Sidebar +By hand"
echo x >>/tmp/origin/README.md; git -C /tmp/origin commit -qam three; echo y >>"$S/README.md"; : >$CALLS
inst --update -y
check "a failed pull stops it" test $STATUS -ne 0
check "before anything is installed" not hit "dnf install"
check "and says what to do" out "Sort out the pull"
check "without going on to the next part" not out "Shell extras"

t "An update from Settings"
fresh; inst -y --only configs
export XDG_RUNTIME_DIR=/tmp/run; mkdir -p $XDG_RUNTIME_DIR; state=$XDG_RUNTIME_DIR/ninomae-update.json
quiet() { timeout 90 python3 -I "$S/setup/background.py" >/tmp/out 2>&1 </dev/null; STATUS=$?; cat $state >>/tmp/out; }
state() { jq -e "$1" $state; }
git -C /tmp/origin commit -q --allow-empty -m "Calendar: from Settings"; quiet
check "gets to the end" state '.state == "done"'
check "every part went somewhere" state '(.parts | length == 8) and all(.parts[]; .status != "wait" and .status != "now")'
check "a part that fails says why" state 'any(.parts[]; .status == "fail" and .msg != "")'
check "it pulled" test "$(git -C "$S" log -1 --format=%s)" = "Calendar: from Settings"
check "one log, and it's there" test -f "$(jq -r .log $state)"
stub sudo '[[ $1 == -n ]] && exit 1; [[ $1 == -A ]] && exit 1; exit 1'
git -C "$S" reset -q --hard HEAD; : >/tmp/rpms; quiet
check "without the password it stops" state '.state == "failed" and (.error | test("password"))'
stub sudo '[[ $1 == -A ]] && shift; [[ $1 == -v || $1 == -n ]] && exit 0; "$@"'
inst --update -y
check "one in a terminal after it clears that" not test -e $state

t "Cancelled during the pull"
fresh; inst -y --only configs
echo old >/tmp/origin/config/gtk-3.0/bookmarks; git -C /tmp/origin add -Af; git -C /tmp/origin commit -qm b; git -C "$S" pull -q
echo mine >"$S/config/gtk-3.0/bookmarks"
stub git '[[ " $* " == *" pull "* ]] && { touch /tmp/pulling; exec sleep 20; }; exec /usr/bin/git "$@"'
bash "$S/install.sh" --update -y >/tmp/out 2>&1 </dev/null & pid=$!
for _ in $(seq 100); do [[ -e /tmp/pulling ]] && break; sleep 0.1; done; sleep 0.3; kill -TERM $pid; wait $pid; rm -f $BIN/git
check "edited files are put back" grep -qx mine "$S/config/gtk-3.0/bookmarks"
check "no temporary files are left" not compgen -G "$HOME/.cache/ninomae-install/cmd.*"

t "What it starts doesn't keep the lock"
fresh
stub fc-cache '(sleep 8 </dev/null >/dev/null 2>&1 &)'; inst -y --only configs
stub fc-cache 'exit 0'; inst -y --only configs --redo
check "a program left running" not out "already running"

t "The rest"
fresh; inst --check
check "check fails on an empty home" test $STATUS -ne 0
check "and doesn't say all set" not out "All set"
inst -y --only packages; inst -y --only configs
check "a run right after another isn't refused" not out "already running"
inst --only nonsense
check "an unknown component is refused" out "Unknown component"
inst
check "no terminal and no -y is refused" out "Not running in a terminal"
fresh; a=$(cd ~ && find . -path ./.cache -prune -o -print | sort | md5sum)
inst -y --dry-run; b=$(cd ~ && find . -path ./.cache -prune -o -print | sort | md5sum)
check "a dry run changes nothing" test "$a" = "$b"

echo; if (( fails )); then echo "$fails failed"; exit 1; else echo "All passed"; fi
