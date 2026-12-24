# Checks about the repo ask at session start; reminders about the session stay at Stop


A check whose answer is about the **state of the repo or the machine** (an index behind the files
on disk, a token expiring, a missing conf) runs in a SessionStart hook. When it finds something,
the hook prints an instruction to ask the person up front with AskUserQuestion: fix it this
session, or not this session, each option with what it costs and what stays stale. The decision
is made before any work leans on the stale thing, and the person hears about it once. A reminder
whose trigger is **what this session did** (touched a ledger, pushed without a retro note, ended a
stretch of work) stays a Stop hook, because only the transcript can say it. A hook that prints
nothing when all is well must print something different when it could not run: a silent hook is
indistinguishable from a passing one, and the hub's index check was silent for weeks because a
symlinked path broke its script. Run every new hook once through each path it is reached by.
(Omar, 2026-11-03: "can we shift this hook to a session start hook ... nudges us to use ask
question tool at start of session if we detect things are stale"; "this should be the general
pattern".)
