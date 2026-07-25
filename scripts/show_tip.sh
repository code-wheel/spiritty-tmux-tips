#!/usr/bin/env bash
# Print the current tip. Called by tmux from status-right; which tip shows
# is pure clock math, so no state or background process is needed.

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/helpers.sh"

tips_file=$(get_tmux_option "@tips_file" "$HOME/.config/tmux/tips.txt")
[[ -f "$tips_file" ]] || tips_file="$CURRENT_DIR/../tips.txt"
[[ -f "$tips_file" ]] || exit 0

rotate=$(get_tmux_option "@tips_rotate_seconds" "$(get_tmux_option "status-interval" "15")")
[[ "$rotate" =~ ^[0-9]+$ ]] && (( rotate >= 1 )) || rotate=15

prefix=$(get_tmux_option "@tips_prefix" "💡 ")

# Skip blank lines and comments so the tips file can be annotated freely.
mapfile -t tips < <(grep -vE '^[[:space:]]*(#|$)' "$tips_file")
count=${#tips[@]}
(( count == 0 )) && exit 0

i=$(( ($(date +%s) / rotate) % count ))
printf '%s%s' "$prefix" "${tips[$i]}"
