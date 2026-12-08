# Skills


A skill that does not fire when it should: read its frontmatter `description` first. That
line is the dispatch prompt; an empty or vague one means the skill never auto-triggers. Fix the
description before touching the body. A skill that needs a rubric keeps it in a file next to
`SKILL.md` and reads it at run time, so the rubric can sharpen without the skill changing.

**A skill's scripts live in its own folder.** Put each script in `.claude/skills/<skill>/scripts/`,
not a shared top-level `scripts/`, and give SKILL.md a "Scripts — when to use each" table (script,
what it does, when to reach for it, the exact command), updated in the same change as the script.
Only helpers several skills share stay in `scripts/` / `scripts/lib/`; skill scripts import them by
walking up to the repo root. Hooks and Make targets call the script at its skill path. (Omar,
2026-10-03: "remember this script approach as a standard way of dealing with scripts and
incorporating them into skills" — after the nature-guide scripts moved into their skill folder.)
