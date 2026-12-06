#!/usr/bin/env bash
# The which-key menu, built fresh at every prefix press: session tabs
# first (switching is the most common act), then the curated hotkeys
# read LIVE from the prefix table, then the escape hatches. Running at
# press time means new sessions and rebinds appear with no reload.
# Must stay bash-3.2 compatible (macOS).
#
#   which_key.sh            show the menu on the pressing client
#   which_key.sh --print    print the entries (tests)
#   which_key.sh --off      disable the menu and restore the raw prefix

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

pk=$(get_tmux_option "prefix" "C-b")

if [[ "${1:-}" == "--off" ]]; then
    tmux set-option -g @tips_which_key off
    bound=$(get_tmux_option "@tips_which_key_bound" "")
    [[ -n "$bound" ]] && tmux unbind-key -T root "$bound" 2>/dev/null
    tmux unbind-key -T root "$pk" 2>/dev/null
    tmux set-option -g @tips_which_key_bound ""
    tmux display-message "raw prefix restored — set @tips_which_key menu to bring the window back" 2>/dev/null
    exit 0
fi

args=()
add() { args+=("$1" "$2" "$3"); }

# ── session tabs ─────────────────────────────────────────────────────
# Numbered 1-9. The glass session (or anything the user excludes) never
# appears: attaching the glass inside the glass is an infinite mirror.
exclude=$(get_tmux_option "@tips_menu_exclude" "$(get_tmux_option "@sessiontabs_exclude" "")")
me=$(tmux display-message -p '#{client_session}' 2>/dev/null)
i=0
while IFS= read -r s; do
    [[ -n "$s" ]] || continue
    [[ " $exclude " == *" $s "* ]] && continue
    i=$((i + 1))
    (( i > 9 )) && break
    if [[ "$s" == "$me" ]]; then
        add "$s ←" "$i" ""
    else
        add "$s" "$i" "switch-client -t $(printf '%q' "$s")"
    fi
done < <(tmux list-sessions -F '#{session_name}' 2>/dev/null)
(( i > 0 )) && args+=("")

# ── hotkeys, read live from the prefix table ─────────────────────────
while IFS='|' read -r k desc; do
    [[ -n "$k" ]] || continue
    line=$(tmux list-keys -T prefix "$k" 2>/dev/null | head -1)
    [[ -n "$line" ]] || continue
    cmd=$(awk '{ for (f = 5; f <= NF; f++) printf "%s%s", $f, (f < NF ? " " : "") }' <<< "$line")
    [[ -n "$cmd" ]] || continue
    add "$desc" "$k" "$cmd"
done <<'EOF'
D|≡ dashboard
J|jump to the agent needing you
A|agent check
T|tips line on/off
B|status bar on/off
i|agent labels in the bar on/off
P|next preset (calm → full → …)
/|cheatsheet
[|scrollback (copy mode)
c|new window
z|zoom pane
d|detach
EOF

args+=("")
add "classic prefix (again = raw)" "$pk" "switch-client -T prefix"
add "disable this window" "X" "run-shell \"$(printf '%q' "$CURRENT_DIR/which_key.sh") --off\""

if [[ "${1:-}" == "--print" ]]; then
    n=0
    while (( n < ${#args[@]} )); do
        if [[ -z "${args[$n]}" ]]; then
            printf '──\n'
            n=$((n + 1))
        else
            printf '%s|%s|%s\n' "${args[$n]}" "${args[$((n+1))]}" "${args[$((n+2))]}"
            n=$((n + 3))
        fi
    done
    exit 0
fi

exec tmux display-menu -T "#[bold]$(human_key "$pk") — hotkeys" "${args[@]}"
