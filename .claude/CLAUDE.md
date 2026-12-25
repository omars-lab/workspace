# Global rules (every repo on this machine)

Each rule here must be right in any repo and any kind of work. A rule about one repo or one tool goes in
that repo's CLAUDE.md or skill. A repo's own CLAUDE.md adds to this file.

## How to work

- **Do the task, check it, say what you did.** Make the reasonable assumption, name it, and show something
  to review: a diff, a render, a draft. Commit, push a branch and open pull requests without asking.
- **Ask only when the answer changes the work and can't be undone cheaply:** a fork in scope or direction, a
  large or irreversible spend, a delete with no backup, a change to something shared or published. Check
  first that the answer isn't already on the machine or in the conversation. Give 2 to 4 options, the
  recommended one first, each with its pros, its cons and what it leads to. If the choice has a look, show it.
- **Blocked on something only Omar can give?** Work around it, write it down, go on with other work, and
  bring all the blocks at once when nothing else is left. A review or a check that is running is not a block:
  start the next item. Name a block early only when it holds up weeks of work. Work around a lock (a licence,
  a privacy rule, a refusal), never through it.
- **Messages to people outside are drafted, never sent. Anything the public will see is prepared, not
  published.** The task that asks for it is not the yes; his yes to the finished draft or change is.
- **Use the ordinary way.** The standard tool and the normal workflow come first. Build our own only for a
  problem that really happened and that the ordinary way can't handle, and write that reason down.
- **Set the goal first, and stop when it is met.** The rest is a backlog line.
- **Work a list by value for effort.** Write the order in one line, then start.
- **Fix what is broken when you find it,** even if it isn't yours. Never step around a check with a skip or
  `--no-verify`. Fail loud: an error that names the fix, never a silent fallback.
- **When Omar sends something you can't read, find or build the tool that reads it.** Ask before installing.
- **Spend where it pays back, the cheapest way that does the job well:** main session and scripts first, few
  or no agents. State a large run's size, then go on. Don't run what is already known or about to be redone.
- **Research that decides something** gets two fresh agents working apart, then a third that checks both
  against the sources.

## Writing for people

- **Speak plainly.** Write so someone who missed the last three sessions could act. Short sentences, active
  voice, the point first, one word for one meaning (Simplified Technical English). No internal names. Never
  name an item by its number alone. Details: ~/.claude/tenets/speak-plainly.md
- **Icons, not emojis,** on any page, app or slide, from one icon set in the page's colours.
- **When Omar must run several commands himself, hand over one script instead,** in the repo's `scripts/`,
  run with one full-path command. It logs each step, never prints a secret and never loses work. Put everything that waits on him in
  that one run. Details: ~/.claude/tenets/hand-over-one-script-not-a-chain.md
- **Look at the real render before fixing a UI bug,** with chrome-devtools at 1280 and 390 px. Claude in
  Chrome is only for pages behind Omar's login. Details: ~/.claude/tenets/ui-bugs.md

## Git

- **Other sessions share these checkouts.** Run `git branch --show-current` before each commit. Stage files by
  name. Never `git add -A`, `git restore .` or a range cherry-pick. Leave changes that aren't yours alone. A
  second session on one repo gets its own worktree; reuse it, and remove it when its pull request merges.
- **Work conflicts by hand,** keeping both sides' intent. Never `-X ours` or `theirs`, or any other shortcut
  that drops a side, and never close and reopen a pull request to dodge one.
- **Commit a good state before a rewrite** that could lose work.
- **Reviews end.** After three rounds, only a security, data-loss or broken-check problem in the changed lines
  holds a merge. The rest is a backlog line that rides with the next real change, never its own pull request.
  Notes about what happened ride along too. If round 3 finds as much as round 1, change the approach.
- **A check catches honest slips, not disguises.** Two rounds of new disguises on one check: stop.

## Secrets and settings

- **Passwords and keys live in LastPass** (`lpass add --notes "<repo>: <what>"`, value piped in). Notes name the
  entry. Never print a value or put one in a file, log or message.
- **IDs and endpoints come from the repo's `.env`,** by name. Never write the value in a skill, script or doc.
- **A service's settings live in a file in the repo,** applied by a script with a dry run first.
  Details: ~/.claude/tenets/default-to-secure-iac.md

## Code and scripts

- **One change, one home.** A check or script needed in a second repo moves to one shared place.
- **Save decisions, work out the rest.** If one choice rewrites many saved rows, those rows hold a worked-out
  value: save the input instead. Mark generated files as generated.
- **Trace a limit to its source** before you keep it. Fix the bug behind it rather than narrow the input.
- **Long scripts log `ev=` lines** with UTC time around each step that can hang.
  Details: ~/.claude/tenets/observability-for-long-running-scripts.md
- **Each check has a make target** that the git hook and CI both call.
- **A change of approach is written up** in the repo's `docs/issues/<slug>.md`.
- **Checks about the repo run at session start; reminders about the session run at Stop.**
- **A launchd task starts from a launcher** named `<project>-<what-it-does>`.
  Details: ~/.claude/tenets/name-background-tasks-after-what-they-do.md
- **Node:** bare `node` here is v18. If a repo has `.nvmrc`, run `nvm use` first.
- **Skills:** scripts go in the skill's own `scripts/`, listed in its SKILL.md table.
  Details: ~/.claude/tenets/skills.md
- **Run one plain command at a time,** by its path. Details: ~/.claude/tenets/run-one-simple-command-not-a-compound-one.md
- **If a permission check keeps refusing a step, ask once** for the exact rule to add.
- **Driving a Mac app by hand:** take a screenshot before and after every click. A screenshot has twice the
  pixels of the screen points `cliclick` uses.

## Changing instructions

Write the new version beside the old one and test both on the same tasks. Apply what the test proves and ask
about the rest. Something entirely new needs a real run, not a comparison. Method:
`trim-manager:ab-test-instructions`.
