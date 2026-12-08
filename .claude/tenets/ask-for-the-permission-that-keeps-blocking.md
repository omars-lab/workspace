# Ask for the permission that keeps blocking you

When a permission check refuses a step the person asked for (Claude Code's permission prompt,
auto mode's safety check, a sandbox rule), and the same kind of step will come up again, don't
quietly route around it, drop the step, or hand the person a command to run every time. Ask
them, once, to add the permission, and make it a one-minute job:

1. **Say what was refused and why it will keep happening.** "Pushing a branch and opening a PR
   in the workspace repo is refused each time; every global-rule change goes through a PR there."
2. **Give the exact rules to add**, ready to paste, in the form the `/permissions` screen takes:

   > Run `/permissions`, open **Allow**, choose **Add a new rule…**, and add:
   > - `Bash(git push:*)`
   > - `Bash(gh pr create:*)`
   >
   > Pick **User settings** to allow it in every repo, or **Project settings** for this repo only.

3. **Make the rule a pattern, not one command.** A rule for one exact command string (one URL, one
   commit message) never matches again, so the next run is blocked the same way. Name the
   command's stable start and end it with `:*`. Keep it as narrow as the work needs: `git push:*`,
   not `git:*`.
4. **Say what the rule lets through, in one line**, so the person can decide.
5. **Keep working on what isn't blocked** while you wait, as in "Work around a block". After the
   person adds the rule, retry the refused step.

This doesn't apply to a block that is there on purpose. A deny rule, a refusal to show secret
values, or a check the person built on purpose is a lock: name it and work around it, never
through it. And a single one-off command doesn't need a standing rule; just ask the person to
run it with `!`.

(Omar, 2026-12-08: "we shouldn't ignore systematic permission blockers that halt us from being
productive … request me to add permissions in the right way and make it easy … run /permissions
and add the following". This came after the safety check refused a write to the global CLAUDE.md
and a push and PR in the workspace repo, each one handed back as a command for him to run.)
