#!/usr/bin/env bash
# Paste the SYSTEM clipboard into a pane — the mouse path terminals
# can't offer inside tmux: plain ctrl+V goes to the app, and mouse
# mode swallows the terminal's own right-click paste, so the safe
# menu grows this entry instead.
#
# Desktop: read wl-paste/xclip, borrowing the desktop session's
# display vars when the tmux server was born headless (same trick as
# tmux-clip). Anywhere else (SSH, no clipboard tool): fall back to
# tmux's own paste buffer. Always paste BRACKETED (-p) so multiline
# clipboard content can't auto-execute in a shell.

pane="${1:-}"
[[ -n "$pane" ]] || exit 0

if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" && -z "${TIPS_NO_DISPLAY_HEAL:-}" ]]; then
    pid=$(pgrep -u "$USER" -n gnome-shell 2>/dev/null || pgrep -u "$USER" -n Xorg 2>/dev/null || true)
    if [[ -n "$pid" && -r /proc/$pid/environ ]]; then
        while IFS='=' read -r -d '' k v; do
            case "$k" in
                DISPLAY|XAUTHORITY|WAYLAND_DISPLAY|XDG_RUNTIME_DIR) export "$k=$v" ;;
            esac
        done < "/proc/$pid/environ"
    fi
fi

if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-paste >/dev/null 2>&1; then
    wl-paste --no-newline 2>/dev/null | tmux load-buffer -b tipspaste -
elif [[ -n "${DISPLAY:-}" ]] && command -v xclip >/dev/null 2>&1; then
    xclip -o -selection clipboard 2>/dev/null | tmux load-buffer -b tipspaste -
else
    # No clipboard tool reachable: the tmux buffer is the best truth
    # we have (mouse-selection copies land there too, via copy-pipe).
    exec tmux paste-buffer -p -t "$pane"
fi
tmux paste-buffer -p -d -b tipspaste -t "$pane" 2>/dev/null || \
    tmux paste-buffer -p -t "$pane" 2>/dev/null
exit 0
