---
date: 2026-12-08
repo: workspace
session: automation-hub-50
branch: discovery/first-shortlist, PRs #19, #20, #21 (and omars-lab.github.io#288)
folded: no
---

## Snags
- `claude-studio-launch/scripts/claude-local.sh`: Claude Code assumes 1M tokens of context for a
  model it doesn't know, so a local session would grow past the server's 131K. Fixed with
  `--settings {"autoCompactWindow": <load.context>}`; any launcher for an unknown model needs it.
- `claude-local.sh` swap: Claude Code's background and subagent requests go to the router's
  default unless `ANTHROPIC_DEFAULT_*_MODEL` / `ANTHROPIC_SMALL_FAST_MODEL` are set, which would
  reload the other model mid-swap. Now set to the launched setup.
- `zsh -ic '…'` in a Bash tool call hung with no stdin; add `</dev/null` when testing profile
  functions.
- `local-model-discovery/scripts/discover.py` first runs listed vision, decision and other
  vendors' fine-tunes; filter added. Expect more false positives as new orgs appear.

## Worth copying
- Page comments on the blog draft (answer-page-comments) turned five rounds of structure changes
  into closed threads with after pictures in about an hour.
- Asking once with a rendered option table (swap on launch vs side by side vs check only) settled
  the Studio's memory question before any code was written.
