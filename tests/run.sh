#!/usr/bin/env bash
# spiritty tips (once tmux-tips): the test suite. Runs against throwaway tmux servers on private
# sockets — never touches a real session. Exit 0 = all green.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOCK_NAME="tmuxtips-test-$$"
SOCK_PATH="${TMUX_TMPDIR:-/tmp/tmux-$(id -u)}/$SOCK_NAME"
WORK=$(mktemp -d)
PASS=0 FAIL=0

cleanup() {
    tmux -L "$SOCK_NAME" kill-server 2>/dev/null
    tmux -L "$SOCK_NAME-outer" kill-server 2>/dev/null
    rm -rf "$WORK"
}
trap cleanup EXIT

# Every tmux call in the suite, scripts included, gets -f /dev/null. If a
# scratch server dies mid-run (tmux 3.5a can crash), commands like
# list-keys start a new one, and without this it would load the user's
# own ~/.tmux.conf and plugins.
mkdir -p "$WORK/shim"
printf '#!/bin/sh\nexec %s -f /dev/null "$@"\n' "$(command -v tmux)" > "$WORK/shim/tmux"
chmod +x "$WORK/shim/tmux"
PATH="$WORK/shim:$PATH"

# A new tmux server picks vi copy-mode keys when EDITOR or VISUAL holds
# "vi" (npx sets EDITOR=vi). The mouse-drag checks expect the default
# emacs keys, so no scratch server may see either variable.
unset EDITOR VISUAL

# Every tmux/script invocation is pointed at the scratch server via $TMUX.
tt()  { TMUX="$SOCK_PATH,0,0" tmux "$@"; }
run() { TMUX="$SOCK_PATH,0,0" TMUX_TIPS_NOW="${NOW:-}" "$@"; }

fresh_server() {
    tmux -L "$SOCK_NAME" kill-server 2>/dev/null
    tmux -L "$SOCK_NAME" -f /dev/null new-session -d -x 200 -y 50
}

check() {  # check <description> <actual> <expected-substring>
    local desc="$1" actual="$2" want="$3"
    if [[ "$actual" == *"$want"* ]]; then
        echo "ok   - $desc"; PASS=$((PASS+1))
    else
        echo "FAIL - $desc"
        echo "       expected substring: $want"
        echo "       actual: $actual"
        FAIL=$((FAIL+1))
    fi
}

check_not() {  # check_not <description> <actual> <forbidden-substring>
    local desc="$1" actual="$2" bad="$3"
    if [[ "$actual" != *"$bad"* ]]; then
        echo "ok   - $desc"; PASS=$((PASS+1))
    else
        echo "FAIL - $desc (found forbidden: $bad)"
        echo "       actual: $actual"
        FAIL=$((FAIL+1))
    fi
}

echo "── show_tip.sh ──"
fresh_server
printf 'alpha\nbravo\ncharlie\n' > "$WORK/tips.txt"
tt set -g @tips_file "$WORK/tips.txt"
tt set -g @tips_prefix ""
tt set -g @tips_rotate_seconds 15

NOW=0;  check "tip 0 at t=0"        "$(run "$ROOT/scripts/show_tip.sh")" "alpha"
NOW=15; check "tip 1 at t=15"       "$(run "$ROOT/scripts/show_tip.sh")" "bravo"
NOW=30; check "tip 2 at t=30"       "$(run "$ROOT/scripts/show_tip.sh")" "charlie"
NOW=45; check "wraps back at t=45"  "$(run "$ROOT/scripts/show_tip.sh")" "alpha"

NOW=0; check "empty prefix stays empty (not default emoji)" "[$(run "$ROOT/scripts/show_tip.sh")]" "[alpha]"

# Another tool's line in the rotation, every Nth turn, while it's fresh
printf '➜ framework needs you\nsecond line\n' > "$WORK/extra.txt"
tt set -g @tips_prefix "💡 "
tt set -g @tips_extra_file "$WORK/extra.txt"
tt set -g @tips_extra_every 3
NOW=0;  check "extra: a tip on turn 0"            "$(run "$ROOT/scripts/show_tip.sh")" "💡 alpha"
NOW=30; check "extra: its first line on turn 2"   "$(run "$ROOT/scripts/show_tip.sh")" "➜ framework needs you"
NOW=45; check "extra: tips again after it"        "$(run "$ROOT/scripts/show_tip.sh")" "💡 alpha"
printf 'bad\033[31m red\n' > "$WORK/extra.txt"
NOW=30; check "extra: control characters dropped" "$(run "$ROOT/scripts/show_tip.sh")" "bad[31m red"
touch -t 202001010000 "$WORK/extra.txt"
NOW=30; check "extra: a stale file is skipped"    "$(run "$ROOT/scripts/show_tip.sh")" "💡 charlie"
: > "$WORK/extra.txt"
NOW=30; check "extra: an empty file is skipped"   "$(run "$ROOT/scripts/show_tip.sh")" "💡 charlie"
tt set -gu @tips_extra_file
tt set -gu @tips_extra_every
tt set -g @tips_prefix ""
NOW=30; check "extra: off unless set"             "$(run "$ROOT/scripts/show_tip.sh")" "charlie"

printf '# comment\n\n  # indented comment\nonly-tip\n' > "$WORK/tips.txt"
NOW=99999; check "comments and blanks skipped" "$(run "$ROOT/scripts/show_tip.sh")" "only-tip"

printf '# nothing but comments\n\n' > "$WORK/tips.txt"
NOW=0; out=$(run "$ROOT/scripts/show_tip.sh"); rc=$?
check "all-comment file: empty output" "[$out]" "[]"
check "all-comment file: exit 0" "$rc" "0"

tt set -g @tips_file "$WORK/does-not-exist.txt"
NOW=0; check "missing file falls back to bundled tips" "$(run "$ROOT/scripts/show_tip.sh")" "ctrl+b ?"

# shellcheck disable=SC2088  # deliberately storing a literal tilde
tt set -g @tips_file "~/nonexistent-tilde-test.txt"
NOW=0; out=$(run "$ROOT/scripts/show_tip.sh"); rc=$?
check "literal tilde path handled without error (exit 0)" "$rc" "0"

tt set -g @tips_file "$WORK/tips.txt"
printf 'styled\n' > "$WORK/tips.txt"
tt set -g @tips_prefix "TIP: "
NOW=0; check "custom prefix honored" "$(run "$ROOT/scripts/show_tip.sh")" "TIP: styled"

echo "── prefix-key substitution ──"
printf 'prefix x  do the thing\nprefixes stay untouched\n' > "$WORK/tips.txt"
tt set -g @tips_file "$WORK/tips.txt"
NOW=0;  check "word 'prefix' rendered as real key" "$(run "$ROOT/scripts/show_tip.sh")" "ctrl+b x  do the thing"
NOW=15; check "'prefixes' substring untouched" "$(run "$ROOT/scripts/show_tip.sh")" "prefixes stay untouched"
tt set -g prefix C-a
NOW=0;  check "remapped prefix respected" "$(run "$ROOT/scripts/show_tip.sh")" "ctrl+a x"
tt set -g @tips_show_prefix off
NOW=0;  check "substitution can be disabled" "$(run "$ROOT/scripts/show_tip.sh")" "prefix x"
tt set -g prefix C-b

echo "── tips.tmux status-right wiring ──"
fresh_server
tt set -g status-right "existing %H:%M "
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
check "appends after existing content" "$out" "existing %H:%M "
check "tip command present" "$out" "show_tip.sh"

run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
one=${out//show_tip.sh/}
check "no double-append on reload" "$(( (${#out} - ${#one}) / 11 ))" "1"

check "status-right-length raised" "$(tt show-options -g status-right-length)" "90"

fresh_server
tt set -g status-right 'LEFT #{tips} RIGHT'
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
check "placeholder substituted in place" "$out" "LEFT #("
check "placeholder keeps right side" "$out" "RIGHT"
check_not "placeholder not doubled as append" "$out" '#{tips}'

fresh_server
tt set -g status-right-length 200
run bash "$ROOT/tips.tmux"
check "does not lower a bigger status-right-length" "$(tt show-options -g status-right-length)" "200"

echo "── prefix badge ──"
fresh_server
tt set -g @tips_prefix_hints off   # isolate the badge's client_prefix
tt set -g status-right "clock"
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
check "badge wired with label and live prefix" "$out" 'prefix: #{s/C-/ctrl+/:prefix}'
check "badge lights up while prefix active" "$out" 'client_prefix'
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
one=${out//client_prefix/}
check "badge not double-wired on reload" "$(( (${#out} - ${#one}) / 13 ))" "1"

fresh_server
tt set -g status-right 'LEFT #{tips_prefix_badge} RIGHT'
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
check "badge placeholder substituted in place" "$out" 'LEFT #['
check_not "badge placeholder not left behind" "$out" '#{tips_prefix_badge}'

fresh_server
tt set -g @tips_prefix_hints off
tt set -g @tips_prefix_badge off
tt set -g status-right "clock"
run bash "$ROOT/tips.tmux"
check_not "badge off: not wired" "$(tt show-options -g status-right)" 'client_prefix'

fresh_server
tt set -g @tips_prefix_badge_label "PFX "
tt set -g status-right "clock"
run bash "$ROOT/tips.tmux"
check "custom badge label honored" "$(tt show-options -g status-right)" 'PFX #{s/C-/ctrl+/:prefix}'

echo "── tips.tmux cheatsheet binding ──"
fresh_server
run bash "$ROOT/tips.tmux"
check "cheatsheet bound on default key /" "$(tt list-keys -T prefix | grep -F 'less')" "less"
check "cheatsheet renders real prefix key" "$(tt list-keys -T prefix | grep -F 'less')" "ctrl+b"

fresh_server
tt set -g @tips_show_prefix off
run bash "$ROOT/tips.tmux"
check_not "substitution off: plain less binding" "$(tt list-keys -T prefix | grep -F 'less')" "sed"

fresh_server
tt set -g @tips_cheatsheet_key ""
run bash "$ROOT/tips.tmux"
check_not "empty key disables cheatsheet" "$(tt list-keys -T prefix | grep -F 'less' || true)" "less"

echo "── save_warning.sh ──"
fresh_server
chmod +x "$ROOT/scripts/save_warning.sh" 2>/dev/null

NOW=0; check "disabled by default: silent" "[$(run "$ROOT/scripts/save_warning.sh")]" "[]"

mkdir -p "$WORK/resurrect"
tt set -g @tips_save_warning "2h"
tt set -g @resurrect-dir "$WORK/resurrect"
NOW=0; check "enabled but never saved: warns" "$(run "$ROOT/scripts/save_warning.sh")" "never saved"

touch "$WORK/resurrect/last"
mt=$(stat -L -c %Y "$WORK/resurrect/last" 2>/dev/null || stat -L -f %m "$WORK/resurrect/last")
NOW=$((mt + 60));   check "fresh save: silent" "[$(run "$ROOT/scripts/save_warning.sh")]" "[]"
NOW=$((mt + 7201)); check "stale save: warns with age" "$(run "$ROOT/scripts/save_warning.sh")" "not saved 2h"
NOW=$((mt + 90000)); check "age humanized to days" "$(run "$ROOT/scripts/save_warning.sh")" "not saved 1d"

tt set -g @tips_save_warning "90m"
NOW=$((mt + 4800)); check "minute-unit threshold: 80m old is silent" "[$(run "$ROOT/scripts/save_warning.sh")]" "[]"
NOW=$((mt + 6000)); check "minute-unit threshold: 100m old warns" "$(run "$ROOT/scripts/save_warning.sh")" "not saved 1h"

tt set -g @tips_save_warning "2x"
NOW=$((mt + 999999)); check "invalid threshold: silent, no crash" "[$(run "$ROOT/scripts/save_warning.sh")]" "[]"

tt set -g @tips_save_warning "2h"
tt set -g @tips_save_warning_style "fg=yellow"
NOW=$((mt + 7201)); check "custom style honored" "$(run "$ROOT/scripts/save_warning.sh")" "#[fg=yellow]"

echo "── tips.tmux save-warning wiring ──"
fresh_server
tt set -g status-right "clock"
run bash "$ROOT/tips.tmux"
check_not "warning not wired when option unset" "$(tt show-options -g status-right)" "save_warning.sh"

fresh_server
tt set -g status-right "clock"
tt set -g @tips_save_warning "2h"
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
check "warning wired when enabled" "$out" "save_warning.sh"
check "warning prepended leftmost (ahead of the badge)" "$out" "status-right \"#($ROOT/scripts/save_warning.sh)"
run bash "$ROOT/tips.tmux"
out=$(tt show-options -g status-right)
one=${out//save_warning.sh/}
check "warning not double-wired on reload" "$(( (${#out} - ${#one}) / 15 ))" "1"

echo "── generate_tips.sh ──"
fresh_server
mkdir -p "$WORK/plugins/extrakto" "$WORK/plugins/tmux-resurrect" "$WORK/plugins/unknown-plugin"
tt set-environment -g TMUX_PLUGIN_MANAGER_PATH "$WORK/plugins/"
out=$(run "$ROOT/scripts/generate_tips.sh")
check "core section present" "$out" "tmux basics"
check "detects extrakto" "$out" "extrakto"
check "detects resurrect" "$out" "restore saved sessions"
check_not "silent on unknown plugins" "$out" "unknown-plugin"

mkdir -p "$WORK/plugins/runwatch"
out=$(run "$ROOT/scripts/generate_tips.sh")
check "detects runwatch" "$out" "# ── runwatch ──"
check "runwatch: prefix A" "$out" "prefix A  every agent"
for off in "prefix P" "prefix i" "task label" "dashboard tree" "drag the top bar"; do
    check_not "runwatch: no tip for off-by-default '$off'" "$out" "$off"
done
rm -rf "$WORK/plugins/runwatch"

# installed under their deskblock names (2026-12-05), the two plugins are still known
mkdir -p "$WORK/plugins/deskblock-tmux-tabs" "$WORK/plugins/deskblock-tmux-tips"
out=$(run "$ROOT/scripts/generate_tips.sh")
check "detects deskblock tabs by its new folder name" "$out" "click a session tab to switch sessions"
check "detects deskblock tips by its new folder name" "$out" "kill always asks y/n first"
rm -rf "$WORK/plugins/deskblock-tmux-tabs" "$WORK/plugins/deskblock-tmux-tips"

# and under their spiritty names (2026-12-05, the owner: "they seem more explainable as spiritty")
mkdir -p "$WORK/plugins/spiritty-tmux-tabs" "$WORK/plugins/spiritty-tmux-tips"
out=$(run "$ROOT/scripts/generate_tips.sh")
check "detects spiritty tabs by its folder name" "$out" "click a session tab to switch sessions"
check "detects spiritty tips by its folder name" "$out" "kill always asks y/n first"
rm -rf "$WORK/plugins/spiritty-tmux-tabs" "$WORK/plugins/spiritty-tmux-tips"

tt set -g @tips_file "$WORK/gen-tips.txt"
run "$ROOT/scripts/generate_tips.sh" --write >/dev/null
check "--write creates the file" "$(test -f "$WORK/gen-tips.txt" && echo yes)" "yes"
out=$(run "$ROOT/scripts/generate_tips.sh" --write 2>&1); rc=$?
check "--write refuses to overwrite (exit 1)" "$rc" "1"
run "$ROOT/scripts/generate_tips.sh" --force >/dev/null
check "--force overwrites" "$?" "0"

echo "── reminder & safe menus ──"
fresh_server
tt set -g @tips_reminder off
tt set -g @tips_safe_kill off
run bash "$ROOT/tips.tmux"
check_not "reminder off: no hint" "$(tt show-options -g status-right)" "=tips"
check_not "safe kill off: stock menus" "$(tt list-keys 2>/dev/null | grep MouseDown3Pane)" "confirm-before"
fresh_server
run bash "$ROOT/tips.tmux"
check "reminder wired by default" "$(tt show-options -g status-right)" "=tips"
check "reminder flips to =hide while the tips line is up" \
    "$(tt show-options -g status-right)" "=hide"
tt set -g @tips_scroll_copy off
run bash "$ROOT/tips.tmux"
check_not "scroll_copy off: wheel no longer enters copy mode" \
    "$(tt list-keys -T root 2>/dev/null | grep WheelUpPane)" "copy-mode"
tt set -g @tips_scroll_copy smart
run bash "$ROOT/tips.tmux"
check "scroll_copy smart: wheel scrolls via self-exiting copy mode" \
    "$(tt list-keys -T root 2>/dev/null | grep WheelUpPane)" "copy-mode -e"
check "scroll_copy smart: full-screen apps keep raw mouse" \
    "$(tt list-keys -T root 2>/dev/null | grep WheelUpPane)" "alternate_on"
tt set -g @tips_scroll_copy off
run bash "$ROOT/tips.tmux"
check_not "scroll_copy off again unbinds the smart binding" \
    "$(tt list-keys -T root 2>/dev/null | grep WheelUpPane)" "copy-mode"
run bash "$ROOT/tips.tmux"
check "reminder not duplicated on reload" \
    "$(tt show-options -g status-right | grep -o '=tips' | wc -l | tr -d ' ')" "1"
check "pane right-click kill asks first" \
    "$(tt list-keys 2>/dev/null | grep MouseDown3Pane)" "confirm-before"
check "pane right-click menu carries Paste" \
    "$(tt list-keys 2>/dev/null | grep MouseDown3Pane)" "paste_clip.sh"

echo "── right-click paste: system clipboard reaches the pane ──"
# A PATH shim stands in for xclip so the test never reads the real
# clipboard; DISPLAY is set (any value) so the self-heal stays out
# of the way and the shim is chosen.
mkdir -p "$WORK/bin"
printf '#!/usr/bin/env bash\nprintf "hello-from-the-clipboard"\n' > "$WORK/bin/xclip"
chmod +x "$WORK/bin/xclip"
fresh_server
P=$(tt display -p '#{pane_id}')
PATH="$WORK/bin:$PATH" DISPLAY=:99 WAYLAND_DISPLAY='' TMUX="$SOCK_PATH,0,0" \
    bash "$ROOT/scripts/paste_clip.sh" "$P"
sleep 0.7
check "clipboard text lands in the pane" \
    "$(tt capture-pane -p -t "$P" | tr -d '\n')" "hello-from-the-clipboard"
# Over SSH there is no display and no clipboard tool: the tmux buffer
# is the fallback truth.
fresh_server
P=$(tt display -p '#{pane_id}')
tt set-buffer "buffer-fallback-text"
PATH="$WORK/shim:/usr/bin:/bin" DISPLAY='' WAYLAND_DISPLAY='' TIPS_NO_DISPLAY_HEAL=1 TMUX="$SOCK_PATH,0,0" \
    bash "$ROOT/scripts/paste_clip.sh" "$P"
sleep 0.7
check "no clipboard reachable: tmux buffer pastes instead" \
    "$(tt capture-pane -p -t "$P" | tr -d '\n')" "buffer-fallback-text"
check_not "which-key off by default: prefix stays raw" \
    "$(tt list-keys -T root 2>/dev/null | grep 'C-b')" "which_key"
tt set -g @tips_which_key menu
run bash "$ROOT/tips.tmux"
check "which-key: prefix opens the hotkey window" \
    "$(tt list-keys -T root 2>/dev/null | grep 'C-b')" "which_key.sh"
tmux -L "$SOCK_NAME" new-session -d -s wsess
out=$(run "$ROOT/scripts/which_key.sh" --print)
check "menu lists session tabs" "$out" "wsess|"
check "menu tabs come first, numbered" "$(head -1 <<< "$out")" "|1|switch-client"
check "menu shows a live prefix binding" "$out" "new window|c|new-window"
check "menu offers the raw-prefix escape" "$out" "switch-client -T prefix"
check "menu can disable itself" "$out" "disable this window|X|"
tt set -g @tips_menu_exclude wsess
out=$(run "$ROOT/scripts/which_key.sh" --print)
check_not "excluded session (the glass) never listed" "$out" "wsess|"
tt set -g @tips_menu_exclude ""
tt set -g prefix C-a
run bash "$ROOT/tips.tmux"
check "which-key follows a remapped prefix" \
    "$(tt list-keys -T root 2>/dev/null | grep 'C-a')" "which_key.sh"
run "$ROOT/scripts/which_key.sh" --off >/dev/null 2>&1
check "disable restores the raw prefix" \
    "[$(tt list-keys -T root 2>/dev/null | grep -c 'which_key')]" "[0]"
check "disable flips the option off" "$(tt show -gv @tips_which_key)" "off"
tt set -g prefix C-b
check "window right-click kill asks first" \
    "$(tt list-keys 2>/dev/null | grep MouseDown3Status)" "confirm-before"
check "prefix-armed hints wired" "$(tt show-options -g status-right)" "client_prefix"
check "status toggle bound on B" "$(tt list-keys -T prefix 2>/dev/null | grep -c 'set -g status')" "1"
check "hints name the dashboard key" "$(tt show-options -g status-right)" "D=dash"
tt set -g @tips_prefix_hints off
fresh_server
tt set -g @tips_prefix_hints off
run bash "$ROOT/tips.tmux"
check_not "hints off: none shown" "$(tt show-options -g status-right)" "D=dash"

echo "── copy exit: wiring ──"
fresh_server
stock_format=$(tt show-options -gv 'status-format[0]')
tt set -g status-right "clock"
run bash "$ROOT/tips.tmux"
fmt=$(tt show-options -gv 'status-format[0]')
check "banner wired by default" "$fmt" "to leave: q #[default]"
check "banner wears the copy-mode colours" "$fmt" '#[#{mode-style}]'
check "banner is for copy and view mode only" "$fmt" '(copy|view)-mode'
check_not "default banner promises only q" "$fmt" "Esc or click"
check_not "banner stays out of status-right" "$(tt show-options -gv status-right)" "to leave"
check_not "default level leaves the click alone" \
    "$(tt list-keys -T copy-mode-vi 2>/dev/null | grep MouseUp1Pane)" "copy-mode -q"
run bash "$ROOT/tips.tmux"
fmt=$(tt show-options -gv 'status-format[0]')
check "banner not doubled on reload" "$(grep -o 'to leave: ' <<< "$fmt" | wc -l | tr -d ' ')" "1"
tt set -g @tips_copy_exit easy
run bash "$ROOT/tips.tmux"
fmt=$(tt show-options -gv 'status-format[0]')
check "easy: banner names Esc and click" "$fmt" "to leave: q#, Esc or click #[default]"
check "easy: the new banner replaces the old one" "$(grep -o 'to leave: ' <<< "$fmt" | wc -l | tr -d ' ')" "1"
for table in copy-mode copy-mode-vi; do
    keys=$(tt list-keys -T "$table" 2>/dev/null)
    check "easy ($table): Escape leaves" "$(grep -E ' Escape +' <<< "$keys")" "send-keys -X cancel"
    check "easy ($table): a click leaves" "$(grep MouseUp1Pane <<< "$keys")" "copy-mode -q"
    check "easy ($table): a second click selects its word" \
        "$(grep SecondClick1Pane <<< "$keys")" "select-word"
done
tt set -g @tips_copy_exit off
run bash "$ROOT/tips.tmux"
check "off: status line is stock again" \
    "$([[ "$(tt show-options -gv 'status-format[0]')" == "$stock_format" ]] && echo stock)" "stock"
fresh_server
tt set -g @tips_copy_exit off
run bash "$ROOT/tips.tmux"
check_not "off from the start: no banner" "$(tt show-options -gv 'status-format[0]')" "to leave"

echo "── copy exit: a real client, real mouse events ──"
# The status line only renders for an attached client, and mouse events
# only arrive from one. So a client attaches from inside a pane of a
# second scratch server, and the mouse is typed into it as raw SGR
# sequences. The pane under test shows numbered rows; 29 fit.
OUTER="$SOCK_NAME-outer"
# shellcheck disable=SC2016  # the $ belongs to the script this writes, not to this one
printf 'for i in $(seq 1 200); do echo "row$i alpha$i beta$i"; done\nexec cat\n' > "$WORK/rows.sh"
real_client() {  # real_client <@tips_copy_exit level>
    tmux -L "$OUTER" kill-server 2>/dev/null
    tmux -L "$SOCK_NAME" kill-server 2>/dev/null
    tmux -L "$SOCK_NAME" -f /dev/null new-session -d -x 100 -y 30 "bash $WORK/rows.sh"
    tt set -g mouse on
    tt set -g status-interval 0      # no periodic redraw to lean on
    tt set -g status-right "clock"
    tt set -g @tips_status off       # a short bar: the banner must sit
    tt set -g @tips_reminder off     # beside what is there, not push it
    tt set -g @tips_copy_exit "$1"
    tt set -s copy-command "cat > $WORK/clip.out"
    run bash "$ROOT/tips.tmux"
    tmux -L "$OUTER" -f /dev/null new-session -d -x 100 -y 30 \
        "env -u TMUX tmux -L $SOCK_NAME attach"
    sleep 0.8
}
mouse() {  # mouse <button> <x> <y> <M=press|m=release>
    tmux -L "$OUTER" send-keys -l "$(printf '\033[<%s;%s;%s%s' "$1" "$2" "$3" "$4")"
}
click()  { mouse 0 "$1" "$2" M; sleep 0.05; mouse 0 "$1" "$2" m; }
multiclick() {  # multiclick <x> <y> <n>: n clicks in one burst, as a quick hand makes them. Clicks sent one tmux call
    # at a time took longer than the 0.35 s beat on a slow runner (macOS CI), and the leave came between them
    local s="" i
    for (( i = 0; i < $3; i++ )); do s+=$(printf '\033[<0;%s;%sM\033[<0;%s;%sm' "$1" "$2" "$1" "$2"); done
    tmux -L "$OUTER" send-keys -l "$s"
}
drag_row() {  # hold button 1 across the first 15 cells of row 1 (emacs-style
              # selection stops short of the cursor cell, hence 16); no release
    mouse 0 1 1 M; sleep 0.05; mouse 32 2 1 M; sleep 0.05; mouse 32 16 1 M
}
bar()    { tmux -L "$OUTER" capture-pane -p | tail -1; }
top_row() { tmux -L "$OUTER" capture-pane -p | head -1 | cut -d' ' -f1; }
in_mode() { tt display -p '#{pane_in_mode}'; }
wait_mode() {  # wait_mode <0|1>: poll up to 3s for the pane to be in/out of a mode
    local n=30
    while (( n-- > 0 )); do [[ "$(in_mode)" == "$1" ]] && return 0; sleep 0.1; done
    return 1
}
scroll_back() { tt copy-mode -e; tt send-keys -X -N 5 scroll-up; sleep 0.3; }
clip() { cat "$WORK/clip.out" 2>/dev/null; }
clip_has() {  # wait up to 5 s for the clipboard to hold this: a newer tmux fires a double-click later (CI, macOS, tmux 3.8)
    local i
    for (( i = 0; i < 50; i++ )); do [[ "$(clip)" == *"$1"* ]] && return 0; sleep 0.1; done
    return 0
}

real_client banner
check "at rest: the bar is as usual" "$(bar)" "clock"
check_not "at rest: no banner" "$(bar)" "to leave"
check "at rest: bottom of the output on screen" "$(top_row)" "row173"
scroll_back
check "scrolled back: the banner says how to leave" "$(bar)" "scrolled back · to leave: q"
check "scrolled back: the rest of the bar is still there" "$(bar)" "clock"
tt send-keys -X cancel; sleep 0.3
check_not "banner goes the moment copy mode ends" "$(bar)" "to leave"
drag_row; sleep 0.4
check "mid-drag: a selection is up" "$(in_mode)$(tt display -p '#{selection_present}')" "11"
check_not "mid-drag: the banner does not flash" "$(bar)" "to leave"
mouse 0 16 1 m; wait_mode 0; sleep 0.2
check "drag copies and leaves (stock binding)" "$(clip)|$(in_mode)" "row173 alpha173|0"
tt choose-tree; sleep 0.3
check_not "session picker is not copy mode: no banner" "$(bar)" "to leave"
tt send-keys q

echo "── right-click menu: a way out of copy mode ──"
# The menu opens on the press; a release off an item would close it,
# so menu_open sends the press only. Then the menu is read off the
# screen and its item clicked, so nothing but the menu can do the work.
screen() { tmux -L "$OUTER" capture-pane -p; }
menu_open() { mouse 2 20 10 M; sleep 0.4; }
menu_close() { tmux -L "$OUTER" send-keys Escape; sleep 0.3; }
click_text() {  # click_text <text>: click the first cell of text on screen
    local row col
    row=$(screen | grep -n -m1 -F "$1" | cut -d: -f1)
    [[ -n "$row" ]] || return 1
    col=$(screen | sed -n "${row}p" | awk -v t="$1" '{print index($0, t)}')
    # awk counts bytes; the box border before the text is 3 bytes, 1 cell
    col=$(( col - 2 * $(screen | sed -n "${row}p" | cut -b "1-$col" | grep -o '│' | wc -l) ))
    click "$col" "$row"
}
menu_open
m=$(screen)
check "out of a mode: the menu is as before" "$m" "Kill pane…"
check_not "out of a mode: no exit item" "$m" "Exit"
check "out of a mode: Kill pane is the last row" \
    "$(grep -E '[│├]' <<< "$m" | tail -1)" "Kill pane…"
menu_close
check "out of a mode: Escape closes the menu" "$(in_mode)" "0"
scroll_back
menu_open
m=$(screen)
check "in copy mode: exit item at the bottom" \
    "$(grep -E '│' <<< "$m" | tail -1)" "Exit copy mode (q)"
check "in copy mode: a line splits it off from Kill pane" \
    "$(grep -E '[│├]' <<< "$m" | tail -3 | grep -oE '│ [^│]+│|├─+┤' | tr -d '\n ')" \
    "│Killpane…(x)│├────────────────────┤│Exitcopymode(q)│"
click_text "Exit copy mode"; wait_mode 0
check "clicking the item leaves copy mode" "$(in_mode)" "0"
check_not "the menu closes with it" "$(screen)" "Exit copy mode"
scroll_back
menu_open
click_text "Kill pane…"; sleep 0.3
check "in copy mode: the shared items still run (kill asks first)" "$(bar)" "kill pane 0? (y/n)"
tmux -L "$OUTER" send-keys n; sleep 0.3
check "answering n keeps the pane" "$(tt display -p '#{window_panes}')" "1"
menu_open
tmux -L "$OUTER" send-keys q; wait_mode 0
check "pressing q in the menu leaves copy mode" "$(in_mode)" "0"
tt choose-tree; sleep 0.3
menu_open
check "in the session picker the item names that mode" "$(screen)" "Exit tree mode (q)"
click_text "Exit tree mode"; wait_mode 0
check "and leaves it (send-keys -X cancel would not)" "$(in_mode)" "0"

real_client easy
scroll_back
check "easy: banner names every way out" "$(bar)" "scrolled back · to leave: q, Esc or click"
check "easy: scrolled 5 rows up" "$(top_row)" "row168"
click 8 1; sleep 0.15
check "easy: a click waits a beat (it may be a double-click)" "$(in_mode)" "1"
wait_mode 0
check "easy: a click leaves" "$(in_mode)" "0"
sleep 0.2
check_not "easy: banner gone after the click" "$(bar)" "to leave"
scroll_back
tmux -L "$OUTER" send-keys Escape; wait_mode 0
check "easy: Escape leaves" "$(in_mode)" "0"
rm -f "$WORK/clip.out"; scroll_back
drag_row; sleep 0.05; mouse 0 16 1 m
wait_mode 0; sleep 0.2
check "easy: a drag still copies the scrolled-back text" "$(clip)|$(in_mode)" "row168 alpha168|0"
rm -f "$WORK/clip.out"; scroll_back
multiclick 8 1 2; sleep 0.9; wait_mode 0; sleep 0.2; clip_has "alpha168"
check "easy: a double-click still copies the scrolled-back word" "$(clip)|$(in_mode)" "alpha168|0"
rm -f "$WORK/clip.out"; scroll_back
multiclick 8 1 3; sleep 0.6; wait_mode 0; sleep 0.2; clip_has "beta168"
check "easy: a triple-click still copies the scrolled-back line" "$(clip)|$(in_mode)" "row168 alpha168 beta168|0"
tt copy-mode; tt send-keys -X begin-selection; tt send-keys -X cursor-left
click 8 1; sleep 0.8
check "easy: a click does not throw away a keyboard selection" \
    "$(in_mode)$(tt display -p '#{selection_present}')" "11"
tt send-keys -X cancel
tmux -L "$OUTER" kill-server 2>/dev/null

echo
echo "════════════════════════════"
echo "PASS: $PASS   FAIL: $FAIL"
(( FAIL == 0 ))
