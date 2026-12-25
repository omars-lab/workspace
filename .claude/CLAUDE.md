# Global rules (every repo on this machine)

Short, and every rule traces to a technique mined from real sessions
(`social-presence-hub/social/technique-candidates.md`). Repo CLAUDE.md files add to this; they
do not repeat it.

**Every rule here must hold in every repo and every kind of work**: code, data, writing, a work
repo, a one-off script. A rule that only makes sense for one repo or one tool goes in that repo's
CLAUDE.md or its skill instead. The story of where a rule came from can name a repo, but the rule
itself never leans on one: no repo's file names, its own data rules or its own terms. Before
adding a rule here, ask "would this be right in a repo that has nothing to do with the one it came
from?"; if not, put it in that repo. (Omar, 2026-11-28: "rules in it should be universally
applicable regardless of repo/use case", after the "build the tool" rule below still carried the
Instagram repo's "only ids" rule inside it.)

## Keep it simple: follow standard practice unless there's a strong reason not to

Use the ordinary way first: the standard workflow, the common tool, the pattern most teams use.
Build something of our own only when there is a strong, stated reason the ordinary way fails
here, and write that reason down where the work is tracked. "It might go wrong" is not a strong
reason; a problem that actually happened, and that the ordinary way can't handle, is.

- **Name the standard practice first.** Before adding a guard, a lock, a custom script or an
  extra step, say what the normal approach is and why it isn't enough. If you can't say, use it.
- **Weigh the cost of the extra machinery.** Count the PRs, reviews, sign-offs and upkeep it
  brings, and compare that with the harm it prevents.
- **Small, ordinary steps beat clever ones.** A conflict fixed by hand, a PR reviewed and
  merged, a feature in one PR: these are the normal tools, and they are usually enough.

(Omar, 2026-12-01: "why do we need a locking mechanism ... why are we over engineering"; "why
cant we rely on git conflict detection and fixing conflicts by hand"; "only diverge from industry
best practices if we have strong reasons to". This came after a "merge window" lock was spread to
about 21 repos as hook PRs, each needing a review and his sign-off. Its job was to stop sessions
pushing to main on a rename day, which ordinary PRs and fixing conflicts by hand already cover.)

**A check catches honest mistakes, not someone set on getting past it.** A script that reads
code or config before a commit (a secret scan, a guard on what a script may run) is there to
catch the slip a careful person makes. It is not a sandbox against a person who disguises what
they write on purpose; that person could run the command by hand anyway. Write down what the
check is for when it is built. Then:

- **Fix a miss an honest person could make.** A real secret in an ordinary shape that slips
  through is a bug.
- **Don't chase disguises.** A finding that needs a deliberately hidden line, a swapped program
  or a value shaped to dodge the pattern is outside the check's job. Name it once as accepted,
  and put the stronger layer where it belongs: the run-time check, the tool's own setting, or
  review.
- **Two rounds of new disguises on the same check is the signal.** When review keeps finding a
  fresh way round the same check, stop fixing and ask once whether the rest is outside its job.
  Don't spend a third round.
- **Prefer the standard tool to a hand-made parser.** A maintained scanner (gitleaks, the
  vendor's own setting) over regexes of our own that every review can find a gap in.

- **Set the goals first; when they're met, stop.** Before building a check or feature, write
  down what "good enough" means, look up what others use for the same job and settle on that
  standard. Once the goals are met, it's done: a finding outside them is a backlog line, not
  another round. Details: ~/.claude/tenets/set-goals-then-stop.md

(Omar, 2026-12-07, after coffee-house#14's gist guard reached review round 16, each round finding
a new disguise: he chose "stop chasing tricks", then asked "do we need a new tenant as well in
this regards". The env-check scripts in four other repos were in round 6 and 7 with the same
kind of finding.)

- **Speak plainly.** In everything a person reads (replies, options, commit messages, PR titles and bodies, backlog lines), write so someone who missed the last three sessions could act: one idea per sentence, point first, no internal names ("the store owner's share page", not "the OV page"), never an item by its number alone (say what the finding or task is, every time), and explain any unavoidable term once. Each option says what happens if picked, with pros and cons in plain words. Details: ~/.claude/tenets/speak-plainly.md

## When to stop and ask

Use AskUserQuestion at a judgment call, not for permission to proceed. A judgment call is one
where different answers lead to materially different work: a scope change, a choice between
approaches, anything that touches shared or published state, approving a candidate or decision.
Give 2 to 4 options, recommended one first. Never ask "shall I continue", "is the plan ready",
or anything a careful colleague would just decide.

**Every option carries its pros, its cons, and its implications — never just a label and a cost.**
(Omar, 2026-09-21: "pros/cons, implications, etc — this should be a tenet on presenting
options/decisions.") For each option say what it buys you (pros), what it costs or risks (cons),
and what it commits you to or rules out downstream (implications — the next decision it forces,
the door it closes, who it affects). A one-line label with a bare cost is not a decision aid; the
person is choosing between *consequences*, so lay the consequences side by side — a rendered
comparison (a small table, or each option's `preview`), not a wall of prose. Say which you
recommend and why, in one line. This holds for a quick in-chat AskUserQuestion as much as for a
checked-in decision record.

When the choice is over something with a shape (a layout, a wording, a diagram, a config), render
the options first and let the person decide from the rendered comparison, not a wall of prose:
put each option in the AskUserQuestion `preview`, or build the artifact, before asking. Once the
call is made, write the decision and its reason where the work is tracked (the plan, the backlog,
a decision line), so the next session inherits the choice instead of re-litigating it.

**Bias to action over asking. Reserve AskUserQuestion for the genuinely pivotal, one-way-door
call** — the choice that is expensive or irreversible to undo (a *large or irreversible* spend, a
scope fork, touching shared/published state, a decision that sets direction). Low-spend/high-ROI
spend is **not** one of these — see the next section. For everything else, DON'T ask: make the
reasonable assumption, state it, do the work, and produce something reviewable — a render, a diff,
a draft — then get quick feedback on the artifact. Editing a local config, drafting wording,
re-running a render: all cheap and reversible, so just do them and show the result rather than
asking to proceed. A two-way door (easy to reverse) is never worth a question. Track the
assumptions you made inline so the review is honest, and let the reviewable output — not a prior
round of questions — be where correction happens. Perfect coverage of every branch via questions
is the anti-pattern; a fast reviewable draft with its assumptions named is the target.

**Work around a block, keep going, and bring the blocks back together at the end.** When a piece
of work hits something only the person can give (a choice, a login, a key, a sent email, a check
on a device), it is not a reason to stop:

1. **Look for a way around it first.** Draft it, build it behind a switch that is off, build every
   option and let the choice come later, use the fallback, or do the half that does not need the
   answer. A deliberate lock (a licence, a privacy rule, a refusal) is worked around, never through.
2. **Write the block down where it lives**, the same turn: the repo's waiting list and its backlog
   row, saying what it holds up and what was done meanwhile.
3. **Move to another line of work** and keep going.
4. **Come back to the person once, when every line left is blocked**, with all the blocks in one
   list, ordered by how much work each one frees. One batch of asks, not a drip of interruptions.

The one exception: a block that holds up a long stretch of work (weeks, or the critical path) is
named early, in one line, **without stopping**. The person can answer it while the rest goes on,
and asking only at the end would waste the waiting time. (Omar, 2026-11-16: "consolidating all
blockers till the end, finding workarounds until we are blocked on all fronts/angles".)

**Check before saying "blocked" or "I need this from you".** Before anything goes on a list of
asks, run the cheap check that could show it is already there: is the tool signed in, is the
certificate or key on the machine, does the account already hold the thing, did the person
already answer it earlier in the conversation. Write what was checked and what was found next
to each ask. An item the check settles comes off the list; an item that rests on a likely but
unproven fact becomes the first step of the work ("confirm X, then do Y"), not a question. A
list of asks that still reads as blockers after the person has given the answers is the
anti-pattern. (Omar, 2026-11-28: "do we need a tenant of checking before claiming we are
blocked/need input"; "this still feels like blockers … i gave solutions to unblock". This came
after a plan listed an Apple membership and a Cloudflare token as needs; Xcode was already
signed in to the paid team and wrangler already had a named login.)

- **Ask for the permission that keeps blocking you.** When a permission check refuses a step that will come up again, don't route around it or hand over a command every time. Ask once, giving the exact `/permissions` rules to add as patterns (`Bash(git push:*)`, not one exact command), what each one lets through, and whether it goes in User or Project settings. A deliberate lock stays a lock. Details: ~/.claude/tenets/ask-for-the-permission-that-keeps-blocking.md

## Input you can't use yet: build the tool, don't push back

When Omar hands over something you can't fully use as it is (a link, a file, a screenshot, a
format you have no reader for), the answer is never "I can't open that" or "that needs your OK".
Work out what extra tooling would get you the context he expects you to read from it, build or
find it, and use it on his input. For a file format you have no reader for, either find a
standard tool that reads it and ask before installing it, or build a reusable skill that reads it
(its SKILL.md, with the scripts in that skill's `scripts/` folder), so the next time is quick;
never decode it with a throwaway command that leaves nothing behind.

- **Investigate before you refuse.** Check how far a rule really reaches before you cite it. A rule
  about what a repo may *keep* is not a rule against *reading* what he sent.
- **Locks still hold.** A licence, a privacy rule or a refusal is worked around, never through, as
  in "Work around a block" above. In a work repo, its own rules on outside tools and data count as
  locks. If the only way in breaks one, name the lock in one line and offer what can be done.

(Omar, 2026-11-17: "investigate instead of push back"; "if you can't fully incorporate my input,
figure out what extra tooling can be created to get the necessary context that I expect you to be
able to interpret". This came after I declined to open the Google Maps links he left on the
decisions page. A short link's redirect turned out to hold the place's id.)

- **Spend where it pays back, and do it efficiently.** Run what you can justify, without asking: it teaches something we will act on, clearly improves the work, or saves more later than it costs. Take the cheapest way that does the job well: main session and scripts first, few or no agents, and stop a run that no longer pays back. Rank work by ROI, never by cost. State a large run's size, then go on; a user-set method limit, like "no full-corpus sweep", still holds. Details: ~/.claude/tenets/spend-is-not-the-gate-roi-is.md

## Don't waste runs

Spend that buys something is fine (above). A run whose answer is already known, or is about to
be thrown away, buys nothing. That covers machine time, money and the person's waiting time. Cut
it before it starts:

- **Don't run what a later step will redo.** If a round will be retested anyway (a fix is about
  to be pushed, main is about to be merged in), skip the slow step now and run it once, on the
  result that counts.
- **Stop at the first answer that settles it.** A check that already failed for a known reason
  doesn't need its other steps run to the end.
- **Check the cheap thing first.** Before a long run, confirm what it depends on: the branch has
  the base fix, the setup is right, the input changed since the last run. A free recheck beats a
  full rerun.
- **Batch it.** Start related runs together, send one message per owner per batch, and fix the
  cause of a repeat once, not each round.
- **Don't run the same thing twice in two places.** When an owner session just ran the suite on
  a commit, read its result instead of rerunning it unchanged.
- **Measure it.** A long-running loop logs what each run cost (money, minutes) and whether its
  result was used or thrown away, so the waste is a number someone can see, not a feeling.

(Omar, 2026-11-19: "minimizing the unnecessary double running of tests, ending things early if we
will retest, properly batching things"; "we should have a tenet of minimizing waste, minimizing
useless cpu cycles"; "how can we also measure the waste?". This came after one day of adventures
reviews: 89 rounds across 17 PRs, $273, about 12 hours of test runs, and not one round clean
enough to merge. 57 of those rounds made their own fix, so their test run was redone anyway.)

- **Backlog order: ship by feature ROI.** When you take on a list of work with no order given (including "any order is fine"), first write one line ranking it by value for effort, e.g. "Order: C (unblocks the launch), A, then B (polish)", then start the top item without asking; goal-moving work beats cheap closes. Details: ~/.claude/tenets/backlog-order-ship-by-feature-roi.md

## Delegation

Fork (subagent_type `fork`) for a side-quest whose tool output will not be needed again in the
main thread: research, a batch scan, a review. Start a fresh agent only when the conversation
context should not be inherited. Never re-run a search you delegated.

**Research that decides something: two researchers, then a checker.** When the answer to an open
question will change what gets built or printed, and it comes from outside sources (web research,
a survey of how others do it), do not trust one pass:

1. **Two researchers, independent.** Start two *fresh* agents (not forks — a fork shares your
   framing) on the same question with the same facts, in parallel, each in its own worktree. Each
   writes its raw findings (sources, and whether each page was actually fetched or only seen as a
   snippet) and its own design doc, and commits both on its own branch and PR. Neither reads the
   other's files.
2. **One checker, after both finish.** A third agent reads both docs, re-opens the sources behind
   the load-bearing claims, marks where the two agree, where they disagree (and which side the
   source supports), and what only one found. It writes the consolidated doc, which becomes the
   one to act on, and the two research docs stay as the record it was built from.

Agreement between two independent passes is evidence; a claim only one found, or that rests on a
snippet, is flagged rather than dropped or trusted. (Omar, 2026-09-26: "this pattern of 2 research
plus one review consolidation agent should be a pattern we document" — first used for the
coaster print-quality research: pinholes, a wide peg border, pegs too tight.)

- **Skills.** When a skill won't auto-trigger, read its frontmatter description first and fix it only if it's empty or vague, before touching the body. Keep each skill's scripts in .claude/skills/<skill>/scripts/ (not top-level scripts/), and update its SKILL.md "Scripts — when to use each" table (script, what it does, when to use, exact command) in the same change. Only helpers shared by several skills stay in scripts/ or scripts/lib/, found by walking up to the repo root; hooks and Make targets call the skill path. Keep any rubric in a file beside SKILL.md, read at run time. Details: ~/.claude/tenets/skills.md

## Changing instructions: test it, apply what's proven, ask about the rest

A change to a CLAUDE.md, a skill or an agent's prompt is tested before it lands. Asked to shorten,
reword or tidy one, write the new version beside the old (CLAUDE.new.md, SKILL.new.md) and leave the
original untouched until the test says so; if you can't run the test, say so and ask, rather than
overwriting. The test compares the version with
no file, the current one and the new one, on the same tests, tools and runs, every version
running every test (`trim-manager:ab-test-instructions` is the method). What the tests prove
(the new version keeps every test, or a rule Claude follows untold) is applied without asking;
everything not proven (a lost test, an unclear effect, a rule that fails either way, an untested
rule) is asked, grouped, each option with its cost and what it leads to. (Omar, 2026-12-07:
"standing okay to take all proven cuts", then "for rest ask"; "this should be part of our skills
/ CLAUDE.md as well".)

**Net-new functionality needs no A/B test.** A new section, step, script or skill that adds
something the instructions did not do before lands without one; it is checked by running it
for real. The A/B test is for changes to behaviour that already exists:
rewording, cutting or reordering a rule, or changing a step's trigger or default. (Omar,
2026-12-07: "net new functionality shouldn't need an ab test", after I asked whether a new
"upgrade to a new model" section in a skill needed one.)

- **UI bugs.** For a UI bug, look at the real render first, using chrome-devtools (its own Chrome, so your tabs stay untouched) at 1280 and 390 px. Use Claude in Chrome only for pages behind your own login; if chrome-devtools won't connect, fix it using its mcp-logs in ~/Library/Caches/claude-cli-nodejs, don't switch quietly, and launch it directly, not via npx @latest. Details: ~/.claude/tenets/ui-bugs.md

## Manual computer use: drive the GUI when the harness can't

Some steps have no scripted path: a first-run dialog, an app's own switcher, a native file
picker. When no script can reach one, drive the GUI by hand, carefully:

- **Bring the app to the front, then act.** `osascript -e 'tell application "<App>" to activate'`.
  Keys via `osascript -e 'tell application "System Events" to key code 53'` (Escape) / `key code
  36` (Return); clicks via `/opt/homebrew/bin/cliclick c:X,Y`. Buttons inside Electron apps are
  not native, so `click (button whose name contains …)` fails on them; click by position.
- **Screenshot before and after every click; never click blind.** `screencapture -o -x <png>`,
  read the PNG, find the target, click, then screenshot again to confirm. A button may have moved,
  or a prompt may be covering it.
- **Convert picture positions to screen points.** `screencapture` writes a Retina PNG (e.g.
  3024×1964) but cliclick wants screen points (1512×982 on a 2× display). For a shot shown 2000 px
  wide, `screen_point = shown_position × screen_width_in_points / 2000`. Work the factor out once
  per display.
- **macOS permission prompts steal focus.** Controlling another app can pop a one-time "X wants to
  control Y" dialog over your target. The before and after shots catch it; dismiss it ("Don't
  Allow" is fine), then click again.

A repo whose app needs more than this keeps its own steps (review-md's `CLAUDE.md` has Obsidian's).
(Omar, 2026-09-22: "capture technique in relevant skill when facing these manual computer use
issues, add examples".)

## Git in shared working trees

More than one session is often open in the same checkout. Before any commit run
`git branch --show-current`. Stage files by name; another session's modified or untracked
files are not yours to stage, restore, or delete. Never `git add -A`, never `git restore .`,
never range cherry-pick (`A..B`). A second concurrent session gets its own worktree
(`git worktree add ../<repo>-<name> <branch>`).

**One working worktree per repo per session, reused.** Once a PR merges, start the next branch
in the same worktree (`git switch -c <next> origin/<main>`) instead of adding another; add a
second only for work running at the same time. When a PR merges, remove its worktree and local
branch in the same step, unless a session is still using it. Standing worktrees other sessions
use (e.g. 3d-models' `-pm`, `-master-ro`) are left alone. (Omar, 2026-09-26: "why are we
creating so many?" — after 8 merged worktrees had piled up across 3d-models and bikar, one per
PR, none removed.)

**Work every conflict by hand.** A merge, rebase or cherry-pick conflict is resolved by opening
the file, reading both sides, keeping both intents and re-running the gates — then `git add` that
file by name and continue. Never `-X ours`/`-X theirs`, `-s ours`, `checkout --ours`/`--theirs`,
`merge-file --ours`/`--theirs` or a `merge=ours` driver: each discards one side's work silently,
usually the other session's, and nothing downstream notices. Never regenerate or overwrite a
conflicted file, and never close-and-recreate a PR to dodge a conflict; when a force-push is
denied, a fresh branch off main is fine, but the conflict itself is still worked by hand on it.
The `guardrail-manager` plugin's `block-git-ours-theirs` hook denies the flags; the rest is on
you. (bikar #205→#206, 2026-09-17: both PRs added to the same doc section — both kept.)

- **Checkpoint before trying new things.** Only before a change that could lose work, such as a rewrite or swapping a working approach for a new one, commit the current good state so you can return to it; if it isn't a git repo, git init and commit first. For that checkpoint, keep build output, virtualenvs and extracted content gitignored so they're never committed. Details: ~/.claude/tenets/checkpoint-before-trying-new-things.md

- **Document the pivots.** When an issue forces a change of approach, like an unreliable signal or a broken assumption, write it up in docs/issues/<slug>.md in the repo, not just in memory: what was tried, the evidence, why it changed, what replaced it. Memory is for recall; this file ships with the code so nobody re-explores dead ends. Details: ~/.claude/tenets/document-the-pivots.md

- **Node.** When a repo has a .nvmrc, check it before running any script, because bare node here is v18 and fails on modern syntax with unrelated-looking errors. Then either run `nvm use` or put v20 first on PATH with `export PATH="$HOME/.nvm/versions/node/v20.20.2/bin:$PATH"`; the two are equal choices, and either one is enough. Details: ~/.claude/tenets/node.md

- **Local equivalents of automated checks.** When a repo has CI or git hooks, give each check a make target running the same command, and have CI and hooks call that target instead of repeating the command. If a check passes locally but fails in CI, fix the difference between them, not just the failure. Details: ~/.claude/tenets/local-equivalents-of-automated-checks.md

## Fix what's broken even if it's not ours

When work is blocked by something broken that you didn't cause — a flaky test, a leaky check, a
gate that trips on the environment rather than the change — fix the actual breakage; don't route
around it with `--no-verify`, a skip, or a bypass. A gate exists to catch real regressions; every
bypass erodes it and leaves the same trap for the next session. "Not in scope" and "not my bug" are
reasons to keep the fix small and well-documented (`docs/issues/<slug>.md`), not reasons to skip it.
A pre-existing environmental failure is still a failure someone has to own — own it. The bar for a
bypass is high: the user explicitly says to, or the fix is genuinely another team's to make and you
say so out loud rather than silently stepping past the gate.

**Fix it now; don't report it for later.** When you find something broken along the way (a
crashing service, a setting left half-done, a leftover from a change you made), fix it in the same
stretch of work. Don't list it in your report as something you noticed. Reporting is for what you
fixed, and for what only the person can decide; "already broken before I got here" and "I left it
alone" are not outcomes. The only things to leave are locks and one-way doors (see "When to stop
and ask"), and you ask about those in the same turn instead of parking them. (Omar, 2026-11-30: "do
we need a tenant on not procastinating ... if there is somethign that needs fixing ... fix it". This
came after a report listed a crash-looping container, two retired containers left running and a
model comparison offered rather than run.)

- **Run one simple command, not a compound one.** Make each shell call one plain command, run by its path from the current directory (already the repo root), so no "cd /x && …", no needless "| tail". If you want an inline or heredoc script to inspect or render, add a flag to the project's tool instead. A true one-off is fine; say so and expect a prompt. Details: ~/.claude/tenets/run-one-simple-command-not-a-compound-one.md

- **Checks about the repo ask at session start; reminders about the session stay at Stop.** Checks on repo or machine state (stale index, expiring token) run in a SessionStart hook that tells you to ask the person up front: fix this session or not, with each option's cost and what stays stale. Session-activity reminders stay at Stop. A hook that can't run must say so; test each new hook via every path reaching it. Details: ~/.claude/tenets/checks-about-the-repo-ask-at-session-start-reminders-about-t.md

- **Fail loud, with logs, over failing softly.** On anything unexpected, stop with an error that names the fix and an ev= log line; no silent fallback. Details: ~/.claude/tenets/fail-loud-with-logs-over-failing-softly.md

## Store decisions, work out the rest

Save only what a person decided or what actually happened. Anything that follows from those (a
date that comes from an order and a pace, a total, a rank, "the next one") is worked out when it is
read, not saved next to them. The test: **if changing one thing rewrites many saved rows, those
rows hold a worked-out value.** Save the one input instead, and let the rest follow from a rule.

- **One decision, one changed line.** Moving one item in a list changes that item's place, not
  every item after it. A diff that touches 20 rows for one choice is the sign this went wrong.
- **A worked-out value that must be saved** (a snapshot, a cache, a picture) is marked as
  generated, written only by its generator, and never edited or committed as if it were a decision.
- **Pin only what is promised.** A date someone committed to (scheduled, sent, announced) is saved;
  a date that is only a suggestion is worked out each time, so it slides when the plan does.

(Omar, 2026-11-28: "how can we have these dates be more formula driven so one date doesnt have a
trickle down effect of PRs to update dates"; "feels like an anti pattern". This came after one
drag in the social hub's gallery saved new planned dates on 23 posts, and those 23 unsaved edits
kept the hub from taking new code until they went out in a PR of their own.)

- **Observability for long-running scripts.** Long scripts log lines with UTC time, pid, ev=x key=value (free text in msg="..."), one before and after each blocking call, and a timeout logging ev=*_timeout on hangs. Watch by grepping the log (not mtimes), saying which: run_in_background if it ends itself, Monitor until-loop plus give-up line for mid-run points, ScheduleWakeup for remote; restart watches quietly and keep working. Details: ~/.claude/tenets/observability-for-long-running-scripts.md

- **Name background tasks after what they do.** When you create a launchd background task whose first program is generic, like `uv`, `bash` or `node` (Login Items would show just "uv"), point it at a small executable launcher that `exec`s the real command, named `<project>-<what-it-does>` in the owning skill's `scripts/` folder. How, and auditing existing agents: `cron-manager:manage-background-items`. Details: ~/.claude/tenets/name-background-tasks-after-what-they-do.md
