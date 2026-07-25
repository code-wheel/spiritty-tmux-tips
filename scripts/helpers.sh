# Shared helpers for tmux-tips scripts.

get_tmux_option() {
    local option="$1" default="$2" value
    value=$(tmux show-option -gqv "$option")
    echo "${value:-$default}"
}
