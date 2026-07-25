# tmux-tips 💡

**Learn your tmux bindings by osmosis.** A tiny plugin that shows one rotating
hotkey tip in the status bar you already have — zero screen cost, zero
keystrokes, no popup to remember to open.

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
  fzf-url, yank, and more).
- **Cheatsheet popup** — `prefix + /` opens a scrollable reference in a popup
  (`q` closes). Plain text file, fully yours to edit.
- No daemons, no state, no dependencies. Which tip shows is pure clock math.

## Install

With [TPM](https://github.com/tmux-plugins/tpm):

```tmux
set -g @plugin 'YOURUSER/tmux-tips'
```

Press `prefix + I` to install. Then generate your personal tips file:

```sh
~/.tmux/plugins/tmux-tips/scripts/generate_tips.sh --write
```

Re-run it with `--force` after installing new plugins, or just edit
`~/.config/tmux/tips.txt` by hand — one tip per line.

## Options

Defaults shown; set any of these in `.tmux.conf` before the plugin runs.

```tmux
set -g @tips_file '~/.config/tmux/tips.txt'         # your tip list
set -g @tips_prefix '💡 '                            # shown before each tip
set -g @tips_rotate_seconds '15'                     # rotation period*
set -g @tips_separator '  '                          # between your bar and the tip
set -g @tips_cheatsheet_key '/'                      # '' disables the popup
set -g @tips_cheatsheet_file '~/.config/tmux/cheatsheet.txt'
```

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

- tmux ≥ 3.2 for the cheatsheet popup (`display-popup`); the rotating tips
  work on anything remotely modern.
- bash, standard coreutils. That's it.

## FAQ

**How is this different from tmux-which-key or a command palette?**
Those are *lookup* tools — great when you know something exists. tmux-tips is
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
