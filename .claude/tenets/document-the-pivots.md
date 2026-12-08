# Document the pivots


When an issue forces a change of approach — a signal turns out unreliable, an assumption breaks, a
design has to be reworked — write it up in `docs/issues/<slug>.md` in the repo (not only in memory):
what was tried, what the evidence showed, why the approach changed, and what replaced it. One file
per issue. This is the durable trail a future session (or a reviewer) reads to understand why the
code looks the way it does, so a dead end is never re-explored. Memory notes are for cross-session
recall; `docs/issues/` is the in-repo record that ships with the code.
