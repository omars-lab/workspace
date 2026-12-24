# Trace every limit to its source; lift it if it doesn't belong

A limit is any rule that makes a tool refuse or narrow what it accepts: a name pattern, an allowed
list, a size cap, a "must be run from X", a refusal path. Each one costs the person something every
time it fires. So each one must say where it came from, and must be no wider than that source.

**When a limit fires, or when you write one, ask three questions:**

1. **Where did it come from?** Trace it to its origin: the commit that added it (`git log -S`),
   the doc or message it quotes, the bug it worked around. "It was there" is not an answer.
2. **Does its reach match its source?** A rule from one project, one customer, one tool version or
   one bug does not belong in a tool every project uses. A rule another party set (a platform's
   upload rules, a vendor's naming rule) is theirs to enforce. Our tool may *note* it; it refuses
   only when breaking it would make our own tool fail or lose work.
3. **Is it hiding a bug we can fix?** Many limits exist because some piece breaks on the input
   (quoting, a parser, a path with spaces). Fix that piece, prove it with a test on the odd input,
   then drop the limit. Narrowing the input is the last resort, not the first.

**Then act:**

- **No source, or a source narrower than the rule:** lift it, or narrow it to the source. A refusal
  usually becomes a note (an `ev=` log line that names the source), so the person still knows.
- **A bug behind it:** fix the bug and add a test with the input that used to be refused.
- **A real limit:** keep it, and write its source next to it in the code: who or what set it, and
  the date. Its error names that source, and the fix.
- **Sweep once.** When one limit turns out wrong, grep the same tool for its other refusals (`fail`,
  `exit 1`, `reason=`, regex guards) and run the three questions on each in the same change.

This does not loosen deliberate locks: a privacy rule, a licence, a security check or a person's
own decision stays. It is about limits that crept in for no reason the person would recognise.

(Omar, 2026-12-17: "why are we limiting the folders we support", "why do we have limiting
instructions for no reason", "we need a tenet about finding and addressing limiting instructions
like this ... understanding where they came from ... and what bugs we can fix to lift this". This
came after a session tool refused every folder name with `_` or capitals. The rule came from one
project's setup steps, pasted once, but it had been built into a tool every project uses. An
earlier limit in the same tool was lifted the right way: the log save broke on `"` and `$` in
folder names, so the save was rebuilt without a shell instead of narrowing the names.)
