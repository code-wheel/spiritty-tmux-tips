#!/usr/bin/env bash
# tmux-tips TPM entry point: wires the rotating tip into status-right and
# binds the cheatsheet popup. Safe to run repeatedly (config reloads).

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/scripts/helpers.sh"

tip_cmd="#($CURRENT_DIR/scripts/show_tip.sh)"

wire_status_right() {
    local status_right separator
    status_right=$(get_tmux_option "status-right" "")

    if [[ "$status_right" == *"#{tips}"* ]]; then
        # User placed the placeholder exactly where they want the tip.
        tmux set-option -g status-right "${status_right//"#{tips}"/$tip_cmd}"
    elif [[ "$status_right" != *"show_tip.sh"* ]]; then
        # Append, preserving whatever is already there (clock, continuum
        # hook, battery segments, ...). Never replace the user's bar.
        separator=$(get_tmux_option "@tips_separator" "  ")
        tmux set-option -g status-right "${status_right}${separator}${tip_cmd}"
    fi

    # Tips need breathing room; only ever raise the limit, never lower it.
    local rlen
    rlen=$(get_tmux_option "status-right-length" "40")
    [[ "$rlen" =~ ^[0-9]+$ ]] && (( rlen >= 90 )) || tmux set-option -g status-right-length 90
}

bind_cheatsheet() {
    local key file
    key=$(get_tmux_option "@tips_cheatsheet_key" "/")
    [[ -n "$key" ]] || return 0

    file=$(get_tmux_option "@tips_cheatsheet_file" "$HOME/.config/tmux/cheatsheet.txt")
    [[ -f "$file" ]] || file="$CURRENT_DIR/cheatsheet.txt"

    tmux bind-key "$key" display-popup -w 74 -h 90% -E "less -R '$file'"
}

wire_status_right
bind_cheatsheet
