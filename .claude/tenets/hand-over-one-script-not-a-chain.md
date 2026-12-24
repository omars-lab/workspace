# Hand over one script, not a chain of commands

When the person has to run something themselves and it takes more than a couple of commands, don't
paste a chain of `&&` commands or a numbered list for them to copy one at a time. Write a script,
commit it, and ask them to run that single script with one command.

**Ask only where needed, and reuse first.** The `development-manager:seek-approval` skill does
this. It checks for a standing approval first, then looks in its catalog of hand-off scripts and in
the repo's own targets before anything new is written. Its shared `handoff-lib.sh` gives every
script the log, the single `[y/N]` and the safety checks.

**Never lose meaningful work.** A hand-off script stops on a checkout with unsaved changes or a
merge in progress. It never resets, force-pushes, cleans, stashes or checks out over work. It
fast-forwards only, and it leaves a conflict for a fix by hand. Before anything is deleted or
replaced, a copy is kept (an archive tag, a backup or a dated copy). (Omar, 2026-12-15: "our
scripts should also be oriented to not lose meaningful work".)

**Where it goes.** Every script or batch file the person runs is saved in `scripts/runs/` of the
repo it acts on, and committed before they run it. A run that crosses several repos goes in the
workspace's own top-level repo, if it has one. Name it `YYYY-MM-DD<letter>-<what>.<sh|txt>`: the
day it is handed over, a letter (a, b, c) for that day's order, and what it does, so the folder
lists in run order. After the run, add its row to `scripts/runs/README.md`: when it ran (from its
log) and the result. A file never changes after it has run; a rerun with changes is a new file.
A reusable tool the run calls stays where it belongs (`scripts/migration/`, a skill's `scripts/`).
Never a temp or scratchpad folder: those are wiped, and nobody can look back at them. If no repo
fits, ask where to keep it. (Omar, 2026-12-21: "a scripts folder of all the scripts we ran ...
without secrets, in order, so we can see the history ... instead of piling into a tmp dir".)

**What the script holds.**
- **A name that says what it does.** For example, `2026-01-15a-signoff-and-merge-secrets-sync-prs.sh` or
  `2026-01-15b-retire-old-cloudflare-tokens.sh`. Never `run.sh` or `steps.sh`.
- **A header comment.** It says what the script does, why the person runs it instead of Claude
  (a secret prompt, a sign-off, a sudo step, a deletion that is theirs to make), what it needs first
  (a login, the main checkout on main), and what it changes.
- **A comment on each step.** It says what the step does and why it comes in that order.
- **Safe defaults.** Use `set -euo pipefail` (or your language's equivalent), and full paths for
  every program and folder. Stop at the first failure and name the step that failed. Steps that are
  safe to run twice say so. A destructive step asks first, or waits for a `--go` flag. A dry run is
  the default where the steps change shared state.
- **A log, so a failed run can be debugged without asking.** Write to a log file and to the screen.
  Each line has a UTC time, the pid, and `ev=<step>_start` and `ev=<step>_done` with
  `key=value` pairs, as in "Observability for long-running scripts". Log each command's exit code.
  Log a final `ev=done` or `ev=failed step=<name>` line. Never log a secret value: log names, counts
  and hashes only. Print the log's full path at the start and at the end.

**The ask.** Give one command, with a full `cd` and full paths, that runs the script. Add one line
saying what it will do, and say to send back the last lines of the log, or the log's path, if it
fails. Read the log afterwards; don't ask the person to describe what happened.

**Save the person's time, and keep their approval.** The script does the checking, so the
person only decides. Before it changes anything, it shows what will happen (the commits, the files,
the rows) and asks once, `[y/N]`, for the whole batch. Don't ask once per step. Put every step
that waits on them into one script, or one list, so they approve it in one sitting. (Omar,
2026-12-15: "focus on saving me time and effort, while still seeking my approval in an efficient
fashion".)

**Everything waiting on them goes in the same run.** Before the ask, gather every runnable
step now waiting on the person: their tasks in the session list, the repo's waiting list, PRs only
they merge, a deploy a permission check refused to Claude. Put them all in one batch file and hand
over `run-handoff-batch.sh` (in `development-manager:seek-approval`): it previews every step, asks
one `[y/N]`, runs them in order and logs them to one file. "Only they may do X" puts X in the batch;
it never makes X a second ask. (Omar, 2026-12-16: "why aren't the merges part of the script";
"unify on a single script to run, that logs properly". This came after a hand-off covered the
secret-scan sign-offs, and the three agent-env merges and the gtm deploy were left as separate
steps.)

**When not to.** A single command, or two short ones, can still be given inline. A one-time,
read-only lookup needs no script.

(Omar, 2026-12-15: "instead of running one by one when we have many ... draft a script in the
scripts dir, title it accordingly, add proper comments ... and ask me to run the single script ...
the script should log what's needed in order to debug the execution". This came after a turn
handed him an eight-command `gate.py` sign-off, ack and merge chain to paste, and its merge step
then stopped on findings with no log of where it stopped.)
