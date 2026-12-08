# Run one simple command, not a compound one


Every invocation should be a single, allow-listable command, because one that is not on the
allow list stops the session for a prompt — and three habits make a command un-listable, all
avoidable:

- **`cd` then run.** The shell's working directory is already the repo root; `cd /path && …`
  is redundant *and* the `&&` makes the whole line a fresh string that never matches the list
  (and `cd` in a compound can prompt on its own). Run the tool by its path from where you are.
- **Gratuitous pipes and redirects.** `… 2>&1 | tail -20` makes every call unique. Let the tool
  print and read its output; pipe only to filter a genuine firehose, knowing it forfeits the
  match.
- **Heredoc throwaway scripts.** `cat > /tmp/x.py <<'PY' … PY && python /tmp/x.py` is a second
  copy of something a real tool should do — a new command every time and a rule kept in two
  places. When you reach for an inline script to inspect, render or measure, that is the signal
  to push the variation into the tool as a **parameter** — a path, a scope, a flag — so the call
  site stays one stable command: `tools/render.py --scope <name> --out <dir>` beats a
  heredoc that opens the data and calls `write()` itself.

The difference goes into the tool as data, and
the call site is small, obvious and reusable. A true one-off is fine — say so and expect the
prompt; just don't let one-offs be the default shape of the work.
