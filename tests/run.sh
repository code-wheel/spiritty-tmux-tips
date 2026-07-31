#!/usr/bin/env bash
# tmux-tips test suite. Runs against throwaway tmux servers on private
# sockets — never touches a real session. Exit 0 = all green.

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOCK_NAME="tmuxtips-test-$$"
SOCK_PATH="${TMUX_TMPDIR:-/tmp/tmux-$(id -u)}/$SOCK_NAME"
WORK=$(mktemp -d)
PASS=0 FAIL=0

cleanup() {
    tmux -L "$SOCK_NAME" kill-server 2>/dev/null
    rm -rf "$WORK"
}
trap cleanup EXIT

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
PATH="$WORK/bin:$PATH" DISPLAY=:99 WAYLAND_DISPLAY= TMUX="$SOCK_PATH,0,0" \
    bash "$ROOT/scripts/paste_clip.sh" "$P"
sleep 0.7
check "clipboard text lands in the pane" \
    "$(tt capture-pane -p -t "$P" | tr -d '\n')" "hello-from-the-clipboard"
# Over SSH there is no display and no clipboard tool: the tmux buffer
# is the fallback truth.
fresh_server
P=$(tt display -p '#{pane_id}')
tt set-buffer "buffer-fallback-text"
PATH="/usr/bin:/bin" DISPLAY= WAYLAND_DISPLAY= TIPS_NO_DISPLAY_HEAL=1 TMUX="$SOCK_PATH,0,0" \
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

echo
echo "════════════════════════════"
echo "PASS: $PASS   FAIL: $FAIL"
(( FAIL == 0 ))
