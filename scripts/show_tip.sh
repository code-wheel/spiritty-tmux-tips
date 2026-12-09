#!/usr/bin/env bash
# Print the current tip. Called by tmux from status-right; which tip shows
# is pure clock math, so no state or background process is needed.
# Must stay bash-3.2 compatible (macOS): no mapfile, no associative arrays.

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

tips_file=$(expand_path "$(get_tmux_option "@tips_file" "$HOME/.config/tmux/tips.txt")")
[[ -f "$tips_file" ]] || tips_file="$CURRENT_DIR/../tips.txt"
[[ -f "$tips_file" ]] || exit 0

rotate=$(get_tmux_option "@tips_rotate_seconds" "$(get_tmux_option "status-interval" "15")")
[[ "$rotate" =~ ^[0-9]+$ && "$rotate" -ge 1 ]] || rotate=15

prefix=$(get_tmux_option "@tips_prefix" "💡 ")

# TMUX_TIPS_NOW overrides the clock for deterministic tests.
now=${TMUX_TIPS_NOW:-$(date +%s)}

# Another file's first line, shown in the rotation once every @tips_extra_every turns in place of a tip: a status
# another tool keeps fresh, such as runwatch's next move (~/.cache/runwatch/now.txt). Only while it's fresh (written
# in the last 15 minutes), with no prefix (it carries its own), its control characters dropped.
extra=$(get_tmux_option "@tips_extra_file" "")
if [[ -n "$extra" ]]; then
    extra=$(expand_path "$extra")
    every=$(get_tmux_option "@tips_extra_every" "10")
    [[ "$every" =~ ^[0-9]+$ && "$every" -ge 1 ]] || every=10
    if (( (now / rotate) % every == every - 1 )) && [[ -s "$extra" ]] &&
        [[ -n "$(find "$extra" -mmin -15 2>/dev/null)" ]]; then
        line=$(head -n 1 "$extra" | LC_ALL=C tr -d '\000-\010\013-\037\177' | cut -c1-120)
        if [[ -n "${line//[[:space:]]/}" ]]; then
            printf '%s' "$line"
            exit 0
        fi
    fi
fi

# Skip blank lines and comments so the tips file can be annotated freely.
tips=()
while IFS= read -r line; do
    tips+=("$line")
done < <(grep -vE '^[[:space:]]*(#|$)' "$tips_file")

count=${#tips[@]}
(( count == 0 )) && exit 0

i=$(( (now / rotate) % count ))
tip=${tips[$i]}

# Render the user's real prefix key in place of the word "prefix" —
# "ctrl+b /" beats "prefix /". The tips file keeps saying "prefix", so it
# stays correct if the prefix is ever remapped.
if [[ "$(get_tmux_option "@tips_show_prefix" "on")" == "on" ]]; then
    key=$(human_key "$(get_tmux_option "prefix" "C-b")")
    [[ -n "$key" ]] && tip=${tip//"prefix "/"$key "}
fi

printf '%s%s' "$prefix" "$tip"
