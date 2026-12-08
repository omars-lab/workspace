# Observability for long-running scripts


A script left running and monitored must emit structured, greppable logs, not silence. Every long
loop (a live capture, a batch, a sweep) logs to a file with, on each line: a UTC timestamp, the
`pid`, and a machine-parseable `ev=<event> key=value` shape (space-free keys/values; free text in a
quoted `msg="..."`). Emit a heartbeat around any call that can block — one line *before* the risky
call and one *after* — so a stall is bracketed and `grep "ev=turn" log | tail -1` shows exactly
where it froze. Monitor by grepping that log, never by guessing from file mtimes or `ps`. Any
subprocess that can hang (screencapture, osascript, a network call) gets a timeout that logs
`ev=*_timeout` and recovers, so one blocked call cannot freeze the run for minutes.

**Watching the run, from the session.** When you start something that runs for minutes (a deploy,
a publish, a batch of browser visits, a Scout review), pick one way to hear back, and don't poll:

- **It ends on its own:** start it with Bash `run_in_background`. The session is told when it exits,
  so don't sleep, re-read its output or tail the log while waiting.
- **You need to hear about a point partway through** (a row reaching a state, the first error, a
  stall): use the Monitor tool with an until-loop that greps the run's `ev=` log for the line that
  matters, for example `until grep -q "ev=row_state .*status=review_finished" out/x.log; do sleep 30; done`.
  Always add a give-up line too (`ev=error`, `ev=*_timeout`, or no new line for N minutes), so a
  dead run doesn't keep you waiting.
- **Something outside the Mac that nothing reports back** (CI, a remote queue): ScheduleWakeup,
  spaced to how fast it really changes.

Say in one line which one you started and what will end it. (Omar, 2026-11-02: "do we need a skill
to properly create the monitor?" — the log shape was written down, how to watch it was not.)

**A watch runs beside the work; it is never the work.** Starting or restarting a watch takes one
tool call in the middle of a turn, never a whole turn. When a watch ends or a timed-out one is
restarted, go straight back to the next item in the backlog in the same turn. Only stop when every
line of work is blocked, and then say so with the list of blocks (see "Work around a block"). A
watch that times out with nothing to report is restarted quietly, not announced as news, and never
dropped on your own judgement while the person may still comment. (Omar, 2026-11-29: "why do we
keep pausing work once we refresh the monitor?" This came after three 30-minute comment watches in
a row each ended a turn with only "restarted the watch", and the third one dropped the watch
instead.)
