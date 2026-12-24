# Set the goals first; when they're met, stop

Before building a check, guard or feature, write down what "good enough" means: the goals it
must meet, as checks someone can run. Then look at what others already use for the same job and
settle on that standard unless there's a stated reason it fails here. When the goals are met,
the work is done, even if a review can still think of something it misses.

## How to apply

1. **Goals before code.** List the cases the thing must handle (for a secret check: the slips an
   honest person makes) and the ones it won't (disguises, deliberate bypasses). Put them where
   the work is tracked: the plan, the PR body or the design doc.
2. **Look up the standard first.** Search for how others solve it (the vendor's own tool, the
   common open-source one, the well-known guide). Use it, configured, before writing your own.
   A hand-made version needs a written reason the standard fails here.
3. **Review against the goals.** A finding that shows a goal not met gets fixed. A finding
   outside the goals is a backlog line at most; it doesn't reopen the work.
4. **Repeated new edge cases mean switch, not patch.** When reviews keep finding new edge cases
   in something hand-made, stop patching it and move to the standard tool, accepting the gap
   that tool has.

## Where it came from

Omar, 2026-12-10: "can we not just put an end to this, websearch proper design, see what others
have done and settle for industry standard and add that as a tenant - don't endlessly pursue
perfection, have goals and if we meet them we are good". This came after a hand-written
env-file secret check in 3d-models took 17 review rounds ($27), each finding a new file-name or
file-type edge case.

Related rules in `~/.claude/CLAUDE.md`: "A check catches honest mistakes, not someone set on
getting past it", "Prefer the standard tool to a hand-made parser" and "Review rounds end;
leftovers ride along".
