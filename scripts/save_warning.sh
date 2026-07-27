#!/usr/bin/env bash
# Warn in the status bar when tmux-resurrect's last session save is older
# than a threshold. Deliberately silent when healthy or disabled — a
# warning you see every day stops being a warning.
# Must stay bash-3.2 compatible (macOS).

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

threshold_raw=$(get_tmux_option "@tips_save_warning" "")
[[ -n "$threshold_raw" ]] || exit 0

# Accept plain seconds or a number with an s/m/h/d suffix: 3600, 90m, 2h, 1d.
if [[ "$threshold_raw" =~ ^([0-9]+)([smhd]?)$ ]]; then
    n=${BASH_REMATCH[1]}
    unit=${BASH_REMATCH[2]}
else
    exit 0
fi
case "$unit" in
    m) threshold=$((n * 60)) ;;
    h) threshold=$((n * 3600)) ;;
    d) threshold=$((n * 86400)) ;;
    *) threshold=$n ;;
esac

style=$(get_tmux_option "@tips_save_warning_style" "fg=red,bold")

# Locate the resurrect save dir: explicit resurrect option first, then the
# XDG default, then the legacy location.
dir=$(expand_path "$(get_tmux_option "@resurrect-dir" "")")
if [[ -z "$dir" ]]; then
    for d in "$HOME/.local/share/tmux/resurrect" "$HOME/.tmux/resurrect"; do
        if [[ -d "$d" ]]; then dir="$d"; break; fi
    done
fi

# TMUX_TIPS_NOW overrides the clock for deterministic tests.
now=${TMUX_TIPS_NOW:-$(date +%s)}

if [[ -z "$dir" || ! -e "$dir/last" ]]; then
    # Trailing space: the warning is prepended to status-right and needs
    # a right margin against whatever segment follows.
    printf '#[%s]⚠ sessions never saved#[default] ' "$style"
    exit 0
fi

# -L follows the 'last' symlink; -c is GNU stat, -f is BSD/macOS stat.
mtime=$(stat -L -c %Y "$dir/last" 2>/dev/null || stat -L -f %m "$dir/last" 2>/dev/null) || exit 0
age=$(( now - mtime ))
(( age > threshold )) || exit 0

if   (( age >= 86400 )); then human="$((age / 86400))d"
elif (( age >= 3600 ));  then human="$((age / 3600))h"
else                          human="$((age / 60))m"
fi
printf '#[%s]⚠ not saved %s#[default] ' "$style" "$human"
