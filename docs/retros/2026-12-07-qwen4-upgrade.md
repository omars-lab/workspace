---
date: 2026-12-07
repo: workspace
session: qwen4 upgrade + claude comparison
branch: feat/lmstudio-qwen4-upgrade, PR #11
folded: no
---

## Snags
- `.claude/skills/lmstudio-tuning/scripts/claude-ref.sh`: the first version let its own heredoc reach `claude -p` through stdin, and Claude answered about "the pasted benchmark script". Any script that shells out to `claude -p` needs `stdin=DEVNULL`.
- `claude-ref.sh`: the calling session's `CLAUDE_EFFORT=medium` reached the child `claude`, so "default effort" runs were really medium. Strip it and take the script's own variable instead.
- `lmstudio-tuning` SKILL.md: `lms runtime get <engine>@<ver> -y` selects the new engine even though it prints "Select the runtime using". Now a gotcha; anyone downloading an engine must reselect the old one.
- `lmstudio-tuning` SKILL.md named a plan file and a `lmstudio-tuner` agent that no longer exist; a skill's references to other files need a check when it is touched.

## Worth copying
- Read a new model's real file sizes from the Hugging Face API (`scripts/find-builds.sh`) before sizing the fit; Qwen4's extra n-gram table made the params-times-bits rule 16 GB short.
- One swap window with gates first (memory, thinking off, structured tool calls, 4 parallel), then levers, then put everything back in the same command; 5 minutes of downtime gave a full decision.
