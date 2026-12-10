# spiritty tips for tmux 💡

**Learn your tmux bindings by osmosis.** A tiny plugin that shows one rotating
hotkey tip in the status bar you already have — zero screen cost, zero
keystrokes, no popup to remember to open.

*Part of spiritty. Its sibling, [spiritty tabs](https://github.com/code-wheel/spiritty-tmux-tabs), puts every session on
one line. It was called tmux-tips (and, for a day, deskblock tips); its options keep their `@tips_` names, so a setup
made for it goes on working.*

```
[codex] [main] [resume]          💡 prefix Tab  grab word/path/URL from output  21:04
```

Every 15 seconds the tip rotates. After a week you stop reading them, because
your fingers already know. That's the whole idea.

Inspired by [Zellij's](https://zellij.dev/) built-in hints bar and the
[Tmux Training Wheels](https://timvw.be/2026/02/12/tmux-training-wheels-a-zellij-inspired-shortcut-hints-bar/)
approach — but one line, ambient, and generated from what you actually have
installed.

## Features

- **Rotating tips in `status-right`** — appended to your existing bar, never
  replacing it. Clock/battery/continuum hooks all survive.
- **Tip generator** — builds your tips file from tmux itself: core bindings
  (using your real keys where detectable) plus the keybindings of every
  plugin you have installed (resurrect, extrakto, sessionist, logging,
  fzf-url, yank, runwatch, and more).
- **Cheatsheet popup** — `prefix + /` opens a scrollable reference in a popup
  (`q` closes). Plain text file, fully yours to edit.
- **Stale-save watchdog** (optional, off by default) — if you use
  tmux-resurrect/continuum, warns in the status bar when your last session
  save is older than a threshold. Invisible when healthy: a warning you see
  every day stops being a warning. Continuum fails silently if something
  overwrites `status-right`; this catches it before a crash does.
- **Right-click menu** on a pane: Paste, Zoom, splits, copy mode, and a kill
  that asks y/n first. While the pane is in copy mode (or any mode), the
  last item is "Exit copy mode" (`q`), so you can get out without
  remembering the key.
- No daemons, no state, no dependencies. Which tip shows is pure clock math.

## Install

With [TPM](https://github.com/tmux-plugins/tpm):

```tmux
set -g @plugin 'code-wheel/spiritty-tmux-tips'
```

Press `prefix + I` to install. Then generate your personal tips file:

```sh
~/.tmux/plugins/spiritty-tmux-tips/scripts/generate_tips.sh --write
```

Re-run it with `--force` after installing new plugins, or just edit
`~/.config/tmux/tips.txt` by hand — one tip per line.

## Options

Defaults shown; set any of these in `.tmux.conf` before the plugin runs.

```tmux
set -g @tips_file '~/.config/tmux/tips.txt'         # your tip list
set -g @tips_prefix '💡 '                            # shown before each tip ('' for none)
set -g @tips_rotate_seconds '15'                     # rotation period*
set -g @tips_extra_file ''                           # another file's first line, shown in
                                                     # the rotation now and then (a status
                                                     # another tool keeps fresh, such as
                                                     # ~/.cache/runwatch/now.txt); only
                                                     # while it's under 15 minutes old
set -g @tips_extra_every '10'                        # it takes every Nth turn
set -g @tips_show_prefix 'on'                        # render your real prefix key
                                                     # ("ctrl+b /") in place of the
                                                     # word "prefix" in tips and
                                                     # the cheatsheet
set -g @tips_prefix_badge 'on'                       # labeled "prefix: ctrl+b" badge in
                                                     # status-right; lights up while
                                                     # the prefix is active. Place it
                                                     # yourself with #{tips_prefix_badge}
set -g @tips_prefix_badge_label 'prefix: '
set -g @tips_prefix_badge_style 'dim'
set -g @tips_separator '  '                          # between your bar and the tip
set -g @tips_status 'on'                             # 'off': don't touch status-right
                                                     # (call show_tip.sh yourself, e.g.
                                                     # from a second status line)
set -g @tips_cheatsheet_key '/'                      # '' disables the popup
set -g @tips_cheatsheet_file '~/.config/tmux/cheatsheet.txt'
set -g @tips_save_warning ''                         # e.g. '2h', '90m', '1d' — warn when
                                                     # resurrect save is older than this
set -g @tips_save_warning_style 'fg=red,bold'
set -g @tips_copy_exit 'banner'                      # while a pane is in copy mode, the
                                                     # status line says how to leave.
                                                     # 'easy' also makes Esc and a plain
                                                     # click leave; 'off' is stock tmux
set -g @tips_safe_kill 'on'                          # the right-click menus above; 'off'
                                                     # keeps tmux's stock menus
```

Setting an option to an empty string is respected (it disables the prefix or
the cheatsheet binding); tilde paths are expanded.

\* Rotation can't be faster than your `status-interval` — tmux only re-renders
the bar that often. The plugin raises `status-right-length` to 90 if it's
lower, and touches nothing else.

### Placement

By default the tip is appended to your `status-right`. To control exactly
where it goes, put `#{tips}` anywhere in your own `status-right` and the
plugin will substitute it in place:

```tmux
set -g status-right '#{tips}  |  %H:%M '
```

## Requirements

- tmux ≥ 3.2 for the cheatsheet popup (`display-popup`); on older tmux the
  cheatsheet opens in a window instead. The rotating tips work on anything
  remotely modern.
- bash ≥ 3.2 (macOS system bash works), standard coreutils. That's it.

## Development

```sh
tests/run.sh                                        # test suite (scratch tmux servers, never touches your sessions)
shellcheck -x -s bash tips.tmux scripts/*.sh tests/run.sh
```

CI runs both on Ubuntu and macOS.

## Roadmap

Ideas under consideration — issues and PRs welcome:

- `@tips_random` — shuffle instead of cycling in order
- A toggle binding to hide/show tips once they've done their job
  (Zellij-style "training wheels off")
- "Learned" tips: mark a tip as known and it drops out of rotation
- Plugin-shipped tips: any plugin could ship a `tips.txt` in its repo root
  and the generator would pick it up automatically — zero-maintenance
  coverage for the whole ecosystem

## FAQ

**How is this different from tmux-which-key or a command palette?**
Those are *lookup* tools — great when you know something exists. spiritty tips is
a *discovery* tool: it surfaces bindings you forgot you had, without being
asked. They compose well; use both.

**Does it slow tmux down?**
No. tmux already re-renders the status bar every `status-interval`; the tip
script is one `grep` and one `printf` on that same tick.

**A tip is wrong for my config.**
The generator is best-effort — it reads your real split keys but can't know
everything. The tips file is plain text; fix the line and keep it.

## License

[MIT](LICENSE)
