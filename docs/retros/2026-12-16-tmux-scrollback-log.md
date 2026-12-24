---
date: 2026-12-16
repo: workspace
session: tmux scrollback shortcut
branch: tmux-scrollback-log, PR #25
folded: no
---

## Snags
- `deep-research` skill: its researchers assumed current iTerm2 (3.5+). The installed 3.4.8
  changed the answer: key-map changes need a restart there. Check installed versions
  (`defaults read /Applications/<App>.app/Contents/Info.plist CFBundleShortVersionString`, `tmux -V`)
  before briefing researchers, and pass them in.
- `run-shell` tmux bindings: `"#{session_path}"` in double quotes breaks on `"` or `$` in the folder
  name. `#{q;b:...}` is the only safe combined form. A named buffer with `save-buffer` needs no shell.
- `development-manager:seek-approval` catalog: it has no step that merges a GitHub PR with
  `gh pr merge`. Its `merge-branches` step needs a clean main checkout, and a live dotfiles checkout
  never is one. A one-off script was written instead.

## Worth copying
- Testing a tmux binding with a real key press, with no terminal: run a separate server
  (`tmux -L test`), attach a client through `script -q /dev/null tmux -L test attach`, then
  `tmux send-keys -K -c <client> C-b S`.
- Testing a `defaults write` change on a scratch domain (`com.example.test`) before touching the
  real app's settings.
