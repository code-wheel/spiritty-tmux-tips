#!/usr/bin/env bash
# deskblock tips (for tmux, once tmux-tips): the TPM entry point: wires the rotating tip into status-right and
# binds the cheatsheet popup. Safe to run repeatedly (config reloads).
# Must stay bash-3.2 compatible (macOS).

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/scripts/helpers.sh"

tip_cmd="#($CURRENT_DIR/scripts/show_tip.sh)"

wire_status_right() {
    # 'off' skips status-right wiring for setups that render the tip
    # elsewhere (e.g. a second status line calling show_tip.sh directly).
    [[ "$(get_tmux_option "@tips_status" "on")" == "on" ]] || return 0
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
    if ! [[ "$rlen" =~ ^[0-9]+$ ]] || (( rlen < 90 )); then
        tmux set-option -g status-right-length 90
    fi
}

bind_cheatsheet() {
    local key file cmd pkey
    key=$(get_tmux_option "@tips_cheatsheet_key" "/")
    [[ -n "$key" ]] || return 0

    file=$(expand_path "$(get_tmux_option "@tips_cheatsheet_file" "$HOME/.config/tmux/cheatsheet.txt")")
    [[ -f "$file" ]] || file="$CURRENT_DIR/cheatsheet.txt"
    if [[ "$(get_tmux_option "@tips_show_prefix" "on")" == "on" ]]; then
        # Render the real prefix key in the cheatsheet too (see show_tip.sh).
        pkey=$(human_key "$(get_tmux_option "prefix" "C-b")")
        cmd=$(printf 'sed -e %q %q | less -R' "s|prefix |$pkey |g" "$file")
    else
        cmd=$(printf 'less -R %q' "$file")
    fi

    # display-popup needs tmux >= 3.2; fall back to a window on older tmux.
    if tmux_version_at_least "3.2"; then
        tmux bind-key "$key" display-popup -w 74 -h 90% -E "$cmd"
    else
        tmux bind-key "$key" new-window -n cheatsheet "$cmd"
    fi
}

tmux_version_at_least() {
    local want="$1" have
    have=$(tmux -V | grep -oE '[0-9]+\.[0-9]+' | head -1)
    [[ -n "$have" ]] || return 1
    awk -v h="$have" -v w="$want" 'BEGIN { exit !(h + 0 >= w + 0) }'
}

# Off by default. When @tips_save_warning is set (e.g. '2h'), prepend the
# stale-save watchdog so a warning appears leftmost in status-right.
wire_save_warning() {
    local enabled status_right
    enabled=$(get_tmux_option "@tips_save_warning" "")
    [[ -n "$enabled" ]] || return 0
    status_right=$(get_tmux_option "status-right" "")
    [[ "$status_right" != *"save_warning.sh"* ]] || return 0
    tmux set-option -g status-right "#($CURRENT_DIR/scripts/save_warning.sh)${status_right}"
}

# Always-visible prefix badge: most users don't know what "prefix" means or
# which key theirs is — show it, labeled, and light it up (reverse video)
# while the prefix is active so pressing it gives visible feedback.
# #{prefix} is read live by tmux, so a remap shows up without rewiring.
wire_prefix_badge() {
    [[ "$(get_tmux_option "@tips_prefix_badge" "on")" == "on" ]] || return 0
    local label style badge status_right
    label=$(get_tmux_option "@tips_prefix_badge_label" "prefix: ")
    style=$(get_tmux_option "@tips_prefix_badge_style" "dim")
    # The s/ modifier keeps the value live (a remap shows up untouched)
    # while rendering ctrl the human way instead of tmux's "C-".
    badge="#[${style}]#{?client_prefix,#[reverse],}${label}#{s/C-/ctrl+/:prefix}#[default] "
    status_right=$(get_tmux_option "status-right" "")
    if [[ "$status_right" == *"#{tips_prefix_badge}"* ]]; then
        # User placed the placeholder exactly where they want the badge.
        tmux set-option -g status-right "${status_right//"#{tips_prefix_badge}"/$badge}"
    elif [[ "$status_right" != *"$badge"* ]]; then
        tmux set-option -g status-right "${badge}${status_right}"
    fi
}

# When the tips line is hidden (the default), a tiny dim reminder in
# status-right teaches the key that reveals it. Vanishes automatically
# while the tips line is up (status raised past the reminder threshold),
# and @tips_reminder off removes it entirely.
wire_reminder() {
    [[ "$(get_tmux_option "@tips_reminder" "on")" == "on" ]] || return 0
    local key hide reminder status_right
    key=$(get_tmux_option "@tips_reminder_key" "T")
    hide=$(get_tmux_option "@tips_reminder_hide_at" "2")
    # Two-way: teaches the key to reveal tips when hidden, and the same
    # key to hide them while they're up.
    reminder="#{?#{==:#{status},${hide}},#[fg=colour244]${key}=hide#[default] ,#[fg=colour244]${key}=tips#[default] }"
    status_right=$(get_tmux_option "status-right" "")
    [[ "$status_right" == *"=tips#"* ]] && return 0
    tmux set-option -g status-right "${status_right}${reminder}"
}

# Right-click menus with a SEAT BELT: tmux's stock context menus put
# "Kill" one slip away from "Rename". These replacements keep the useful
# actions and make every kill ask first. @tips_safe_kill off restores
# the stock menus on next server start.
wire_safe_menus() {
    [[ "$(get_tmux_option "@tips_safe_kill" "on")" == "on" ]] || return 0
    # Paste rides the menu because there is no other mouse path to it:
    # ctrl+V goes to the app, and mouse mode swallows the terminal's
    # own right-click paste. paste_clip.sh reads the SYSTEM clipboard
    # (tmux-buffer fallback over SSH) and pastes bracketed.
    local -a items=(
        "Paste"           p "run-shell \"$CURRENT_DIR/scripts/paste_clip.sh '#{pane_id}'\""
        "Zoom"            z "resize-pane -Z"
        "Split right"     "|" "split-window -h -c '#{pane_current_path}'"
        "Split down"      "-" "split-window -v -c '#{pane_current_path}'"
        "Copy mode"       "[" "copy-mode"
        ""
        "Kill pane…"      x "confirm-before -p 'kill pane #P? (y/n)' 'kill-pane -t='"
    )
    # A pane in copy mode (or any mode) also gets a way out at the
    # bottom, since q is easy to forget. copy-mode -q leaves every mode;
    # send-keys -X cancel only works in copy mode. Out of a mode the menu
    # is exactly the list above. Right-clicks in copy mode land here too:
    # the copy-mode tables have no MouseDown3Pane of their own.
    local base inmode a sq="'" esc="'\"'\"'"
    base="display-menu -t= -T '#[bold]pane'"
    for a in "${items[@]}"; do base+=" '${a//$sq/$esc}'"; done
    inmode="$base '' 'Exit #{s/-mode//:pane_mode} mode' q 'copy-mode -q'"
    tmux bind-key -T root MouseDown3Pane if-shell -F -t= '#{pane_in_mode}' \
        "$inmode" "$base" 2>/dev/null || true
    tmux bind-key -T root MouseDown3Status display-menu -t= -T "#[bold]#W" \
        "Rename window"   r "command-prompt -I '#W' 'rename-window -t= %%'" \
        "New window"      c "new-window" \
        "" \
        "Kill window…"    x "confirm-before -p 'kill window #W? (y/n)' 'kill-window -t='" \
        2>/dev/null || true
}

# Touch scrolls that begin near a pane border read as border DRAGS —
# the top bar suddenly grows and the layout shifts mid-scroll. 'off'
# unbinds mouse border-resizing entirely (resize keys still work).
wire_border_drag() {
    [[ "$(get_tmux_option "@tips_border_drag" "on")" == "off" ]] || return 0
    tmux unbind-key -T root MouseDrag1Border 2>/dev/null || true
    tmux unbind-key -T root MouseDragEnd1Border 2>/dev/null || true
}

# Touch devices send scroll-momentum wheel events that dump panes into
# copy mode uninvited (and fight the app's own scrolling).
#   on     stock tmux: wheel-up enters copy mode (q to leave)
#   smart  wheel-up scrolls scrollback via copy-mode -e — it exits by
#          itself the moment you scroll back to the bottom, so there is
#          no mode to escape; full-screen apps still get raw mouse
#   off    unbind entirely; scrollback stays on prefix+[ and mouse drag
wire_scroll() {
    case "$(get_tmux_option "@tips_scroll_copy" "on")" in
        off)
            tmux unbind-key -T root WheelUpPane 2>/dev/null || true ;;
        smart)
            tmux bind-key -T root WheelUpPane if-shell -F -t= \
                '#{?pane_in_mode,1,#{alternate_on}}' \
                'send-keys -M' 'copy-mode -e ; send-keys -M' ;;
    esac
}

# Copy mode freezes the pane, and nothing on screen says why or how to
# get out. While the active pane is in copy mode, the far right of the
# status line says how to leave. tmux redraws the status line by itself
# the moment a mode starts or ends, so there is no hook and no wait.
#   banner  (default) the banner only
#   easy    the banner, and Escape and a plain click leave as well
#   off     stock tmux
# The banner rides the end of status-format[0], not status-right: it is
# never cut by status-right-length, narrow clients keep it (tmux trims
# the right side from its left), and status-right is left alone.
# It hides while a selection is up, so a mouse drag does not flash it.
copy_banner() {  # the status segment for one set of leave keys
    printf '%s' "#{?#{&&:#{m/r:(copy|view)-mode,#{pane_mode}},#{!=:#{selection_present},1}},#[#{mode-style}] scrolled back · to leave: $1 #[default],}"
}

wire_copy_exit() {
    local level keys k old fmt t
    level=$(get_tmux_option "@tips_copy_exit" "banner")
    case "$level" in
        banner) keys="q" ;;
        easy)   keys="q#, Esc or click" ;;
        *)      keys="" ;;
    esac
    old=$(tmux show-option -gqv "status-format[0]")
    [[ -n "$old" ]] || return 0
    # Drop the banner an earlier load left first: a changed level never
    # shows two of them, and 'off' takes it away.
    fmt=$old
    for k in "q" "q#, Esc or click"; do
        fmt=${fmt//"$(copy_banner "$k")"/}
    done
    [[ -z "$keys" ]] || fmt="${fmt}$(copy_banner "$keys")"
    [[ "$fmt" == "$old" ]] || tmux set-option -g "status-format[0]" "$fmt"

    [[ "$level" == "easy" ]] || return 0
    for t in copy-mode copy-mode-vi; do
        tmux bind-key -T "$t" Escape send-keys -X cancel
        # A plain click leaves, but a beat later: a drag or a second
        # click must still land on the scrolled text, not on the bottom
        # of the pane. The second click selects its word at once, and
        # that selection is what calls the leave off.
        tmux bind-key -T "$t" SecondClick1Pane "select-pane ; send-keys -X select-word"
        tmux bind-key -T "$t" MouseUp1Pane run-shell -b -d 0.35 -C \
            "if -F -t '#{pane_id}' '##{?selection_present,0,##{pane_in_mode}}' 'copy-mode -q -t #{pane_id}'"
    done 2>/dev/null || true
}

# @tips_which_key 'menu': pressing the prefix opens a little hotkey
# menu instead of silently arming — every listed key runs its real
# binding (commands are read live from the prefix table, so remaps and
# other plugins' keys stay honest), and pressing the prefix AGAIN
# inside the menu falls through to the classic raw prefix for muscle
# memory. Menus render server-side, so the glass shows them to
# control-mode viewers that never see popups of their own.
wire_which_key() {
    [[ "$(get_tmux_option "@tips_which_key" "off")" == "menu" ]] || return 0
    local pk old
    pk=$(get_tmux_option "prefix" "C-b")
    # A remapped prefix must not leave the old key hijacked — the bound
    # key is recorded so reload and --off can find it.
    old=$(get_tmux_option "@tips_which_key_bound" "")
    [[ -n "$old" && "$old" != "$pk" ]] && tmux unbind-key -T root "$old" 2>/dev/null
    # The script builds the menu at PRESS time: session tabs first,
    # hotkeys read live from the prefix table, so new sessions and
    # rebinds appear with no reload.
    tmux bind-key -n "$pk" run-shell "exec $(printf '%q' "$CURRENT_DIR/scripts/which_key.sh")" \
        2>/dev/null || true
    tmux set-option -g @tips_which_key_bound "$pk"
}

# While the prefix is armed, show what to press next — the moment a
# hint is most valuable is the moment the user has committed to a
# keybinding and is deciding which one.
wire_prefix_hints() {
    local hints seg status_right
    hints=$(get_tmux_option "@tips_prefix_hints" "D=dash · J=jump · A=agents · /=keys")
    [[ -n "$hints" && "$hints" != "off" ]] || return 0
    seg="#{?client_prefix,#[fg=colour244]${hints} #[default],}"
    status_right=$(get_tmux_option "status-right" "")
    [[ "$status_right" == *"$seg"* ]] && return 0
    tmux set-option -g status-right "${seg}${status_right}"
}

# prefix+B: hide/show the whole status bar — full-screen zen in one key.
bind_status_toggle() {
    local key
    key=$(get_tmux_option "@tips_status_key" "B")
    [[ -n "$key" ]] || return 0
    tmux bind-key "$key" if -F '#{==:#{status},off}' \
        'set -g status on ; display "status: on"' \
        'set -g status off ; display "status: off"'
}

wire_status_right
bind_status_toggle
wire_prefix_hints
wire_prefix_badge
wire_reminder
wire_safe_menus
wire_scroll
wire_copy_exit
wire_border_drag
wire_save_warning   # after the badge, so the warning stays leftmost
bind_cheatsheet
wire_which_key      # LAST: it snapshots live prefix bindings into the
                    # menu, so every key must already be bound (run
                    # tips.tmux after other plugins in your conf)
