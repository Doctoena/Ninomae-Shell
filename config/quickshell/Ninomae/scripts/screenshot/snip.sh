#!/usr/bin/env bash
# Finishes a region-selector capture (modules/regionSelector, run detached): crops the frozen frame and
# does the picked action with it. Always removes the frame.
#   snip.sh copy       <frame.png> <WxH+X+Y> <folder to keep it in, or "" to only copy>
#   snip.sh save       <frame.png> <WxH+X+Y> <folder to save it in>
#   snip.sh saveas     <frame.png> <WxH+X+Y> <folder the file chooser starts in>
#   snip.sh file       <picture.png> <frame.png> <folder to keep it in, or "">  (marked up in the selector)
#   snip.sh filesave   <picture.png> <frame.png> <folder to save it in>
#   snip.sh filesaveas <picture.png> <frame.png> <folder the file chooser starts in>
#   snip.sh filesaveto <picture.png> <frame.png> <file to write over>  (a saved picture, marked up again)
#   snip.sh search     <frame.png> <WxH+X+Y> <search engine URL the image URL is appended to>
#   snip.sh ocr        <frame.png> <WxH+X+Y>
# copy and file: copied, kept when there's a folder, then a notification with a preview and Open / Edit / Delete
# (Edit marks it up again in the shell's selector).
# save and filesave: saved to the folder, not copied. saveas and filesaveas: kept where the file chooser says
# (nothing if it's cancelled), not copied
set -uo pipefail
mode=$1 frame=$2 geometry=$3 arg=${4:-}
app=(-a Screenshot)

fail() { notify-send "${app[@]}" -u critical -i dialog-error "$1" "$2"; rm -f "$frame"; exit 1; }
# +repage drops the crop offset, which PNG would otherwise keep (and some apps honour)
crop() { magick "$frame" -crop "$geometry" +repage "$1" || fail "Screenshot failed" "Couldn't crop the screenshot"; }
stamp() { printf 'Screenshot_%s' "$(date +%Y-%m-%d_%H-%M-%S)"; }
# A free name in a folder: Screenshot_<when>.png, _1, _2… for two in the same second
free_name() {
    local dir="${1/#\~/$HOME}" base file n=1
    mkdir -p "$dir" || fail "Screenshot failed" "Couldn't create $dir"
    base="$dir/$(stamp)"
    file="$base.png"
    while [[ -e $file ]]; do file="${base}_$((n++)).png"; done
    printf '%s' "$file"
}
# The file chooser, starting in a folder; prints the path picked (.png added), or nothing when cancelled
ask_where() {
    local dir="${1/#\~/$HOME}" picked
    mkdir -p "$dir" 2>/dev/null
    picked="$(zenity --file-selection --save --confirm-overwrite --title="Save the screenshot" \
        --filename="$dir/$(stamp).png" --file-filter="PNG | *.png" 2>/dev/null)" || return 0
    [[ $picked == *.png ]] || picked="$picked.png"
    printf '%s' "$picked"
}

case $mode in
search)
    crop "$frame"
    # The search engine needs a public URL, so the crop goes to a file host first
    url="$(curl -sf --max-time 30 -F "files[]=@$frame" https://uguu.se/upload | jq -r '.files[0].url // empty')"
    rm -f "$frame"
    [[ -n $url ]] || fail "Image search failed" "Couldn't upload the image"
    exec xdg-open "$arg$url" ;;
ocr)
    crop "$frame"
    # Every installed language (osd is page layout, not a language)
    langs="$(tesseract --list-langs 2>/dev/null | tail -n +2 | grep -vx osd | paste -sd+)"
    text="$(tesseract "$frame" stdout ${langs:+-l "$langs"} 2>/dev/null)"
    rm -f "$frame"
    if [[ -z ${text//[[:space:]]/} ]]; then
        notify-send "${app[@]}" -i document-scanner "No text found" "Nothing readable in that region"
    else
        printf '%s' "$text" | wl-copy
        notify-send "${app[@]}" -i document-scanner "Text copied" "${text:0:200}"
    fi
    exit ;;
copy)
    if [[ -n $arg ]]; then dir=$arg; file="$(free_name "$arg")"
    else dir="" file="$(dirname -- "$frame")/last-screenshot.png"; fi # Not kept: beside the frame, for the preview and Edit
    crop "$file"
    rm -f "$frame" ;;
save)
    dir=$arg file="$(free_name "$arg")"
    crop "$file"
    rm -f "$frame" ;;
saveas)
    file="$(ask_where "$arg")"
    [[ -n $file ]] || { rm -f "$frame"; exit 0; }
    dir="$(dirname -- "$file")"
    crop "$file"
    rm -f "$frame" ;;
file|filesave|filesaveas|filesaveto)
    picture=$frame frame=$geometry # Here the second is the frame, only to remove
    if [[ $mode == filesaveto ]]; then file=$arg; dir="$(dirname -- "$file")"
    elif [[ $mode == filesave ]]; then dir=$arg; file="$(free_name "$arg")"
    elif [[ $mode == filesaveas ]]; then
        file="$(ask_where "$arg")"
        [[ -n $file ]] || { rm -f "$picture" "$frame"; exit 0; }
        dir="$(dirname -- "$file")"
    elif [[ -n $arg ]]; then dir=$arg; file="$(free_name "$arg")"
    else dir="" file="$(dirname -- "$picture")/last-screenshot.png"; fi
    mv -f -- "$picture" "$file" || fail "Screenshot failed" "Couldn't write $file"
    rm -f "$frame" ;;
*) fail "Screenshot failed" "Unknown action: $mode" ;;
esac

copied=1
[[ $mode == *save* ]] && copied=0 # Saving keeps the clipboard as it was
((copied)) && wl-copy --type image/png <"$file"
args=("${app[@]}" -i applications-graphics -h "string:image-path:$file" --action=open=Open --action=edit=Edit)
if [[ -n $dir ]]; then
    if ((copied)); then body="Copied, and saved to ${dir/#$HOME/\~}"; else body="Saved to ${dir/#$HOME/\~}"; fi
    args+=(--action=delete=Delete
           # Keeps "Open" working after this script is gone (shell restart, timeout below)
           -h "string:omarchy-exec-argv:$(jq -cn --arg f "$file" '["xdg-open", $f]')")
else
    body="Copied to the clipboard"
fi
# Waits for a button; gives up after a while so unanswered notifications don't pile up processes
case "$(timeout 30m notify-send "${args[@]}" --wait "Screenshot taken" "$body")" in
    open) xdg-open "$file" ;;
    edit) qs -c Ninomae ipc call region editFile "$file" ;;
    delete) rm -f "$file" ;;
esac
