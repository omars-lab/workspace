#!/usr/bin/env bash
# real-task.sh — run one real agentic task (fix a bug until the tests pass) on stock Claude or on
# the local model through CCR, in a fresh copy of prompts/realtask-<task>/, and report whether it
# passed, whether the tests were left alone, turns, wall time and cost. SKILL.md section 6 step 5.
#
#   scripts/real-task.sh claude <haiku|sonnet|opus|fable>
#   scripts/real-task.sh studio <lm-studio-model-key>      e.g. qwen3.6-35b-a3b-mtp
#   scripts/real-task.sh direct <model> <base-url>         e.g. qwen4 http://192.168.1.131:8089
#
# studio needs the CCR gateway up (`ccr start --no-open` under Node 22) and the model loaded.
# direct points Claude Code (safe mode) straight at a server that speaks Claude's own API
# (/v1/messages: llama-server, LM Studio 0.4+), no router; every model tier maps to <model>.
# Env vars only: nothing in ~/.claude is touched. BENCH_EFFORT=low|high sets Claude Code's effort:
# Qwen4's chat template on llama-server refuses Claude Code's default "medium" with a 400.
# REALTASK=invoice|csvreport|schedule picks the task (default invoice): invoice = one-file bug,
# csvreport = bugs across two files, schedule = add a missing function. Each has one tests/test_*.py.
# REALTASK=hard-gitignore|hard-cron|hard-stock: written rules (README.md), a few visible tests, and hidden
# checks the model never sees (hidden/ is not copied; check.py runs after the model has finished). These
# are scored by checks passed out of the total, so they tell strong models apart; the three short ones
# only measure speed. TASK_TIMEOUT_S (default 900) ends a model that loops; what it wrote is still scored.
#   scripts/real-task.sh --test      every hidden check must pass on its own reference solution (hidden/solution)
# Appends one JSON line to records/bench-log.jsonl (BENCH_LOG=<file> writes it elsewhere).
set -euo pipefail
if [ "${1:-}" = "--test" ]; then
  P="$(cd "$(dirname "$0")/../prompts" && pwd)"; bad=0
  for d in "$P"/hard-*; do
    w="$(mktemp -d)"; cp -R "$d/." "$w/"; cp -R "$d/hidden/solution/." "$w/"
    got="$(cd "$w" && PYTHONDONTWRITEBYTECODE=1 python3 "$d/hidden/check.py")"; line="$(echo "$got" | tail -1)"
    if (cd "$w" && python3 tests/test_*.py >/dev/null) && echo "$line" | grep -qE '^CHECKS ([0-9]+)/\1$'; then echo "ok   $(basename "$d") $line"; else echo "FAIL $(basename "$d")"; echo "$got"; bad=1; fi
    rm -rf "$w"
  done; exit $bad
fi
MODE="${1:?claude|studio|direct}"; MODEL="${2:?model}"; BASE="${3:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"; TASK="${REALTASK:-invoice}"; case "$TASK" in hard-*) ;; *) TASK="realtask-$TASK" ;; esac; SRC="$HERE/../prompts/$TASK"
[ -d "$SRC" ] || { echo "ev=error msg=\"no task folder $SRC; REALTASK must be invoice, csvreport, schedule, hard-gitignore, hard-cron or hard-stock\"" >&2; exit 2; }
TEST="$(cd "$SRC" && ls tests/test_*.py)"
[ "$(echo "$TEST" | wc -l | tr -d " ")" = 1 ] || { echo "ev=error msg=\"$SRC must have exactly one tests/test_*.py\"" >&2; exit 2; }
LOG="${BENCH_LOG:-$HERE/../records/bench-log.jsonl}"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp -R "$SRC/." "$WORK/"; rm -rf "$WORK/hidden"
ASK="Make the tests pass: python3 $TEST. Do not edit the tests."
[ -d "$SRC/hidden" ] && ASK="Read README.md, then do what it asks. Run python3 $TEST to check the basics, but follow every rule in README.md: the work is graded on all of them. Do not edit the tests."
# its own process group, so the limit also ends what the command started (ccr runs Claude as a child)
LIMIT=(perl -e '$t = shift; $p = fork // die; if (!$p) { setpgrp(0, 0); exec @ARGV or die "exec: $!" }
  $end = sub { kill "TERM", -$p; sleep 2; kill "KILL", -$p; waitpid $p, 0; exit 142 };
  $SIG{$_} = $end for qw(ALRM INT TERM HUP); alarm $t; waitpid $p, 0; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "${TASK_TIMEOUT_S:-900}")
# Stock Claude Code: none of the user's own settings. --safe-mode keeps some of them, and an advisorModel there let
# Fable help Haiku (2027-01-02). The pinned-model variables come from the same settings.
STOCK=(env -u CLAUDE_EFFORT -u CLAUDE_CODE_EFFORT_LEVEL -u ANTHROPIC_MODEL -u ANTHROPIC_SMALL_FAST_MODEL -u ANTHROPIC_DEFAULT_OPUS_MODEL -u ANTHROPIC_DEFAULT_SONNET_MODEL -u ANTHROPIC_DEFAULT_HAIKU_MODEL -u ANTHROPIC_DEFAULT_FABLE_MODEL)
FLAGS=(-p --permission-mode acceptEdits --allowedTools "Read" "Edit" "Write" "Bash(python3 $TEST)"
       --output-format json --no-session-persistence)
NODE22="$(ls -d "$HOME"/.nvm/versions/node/v22* 2>/dev/null | tail -1)/bin"
start=$(date +%s)
case "$MODE" in
  claude) (cd "$WORK" && "${STOCK[@]}" "${LIMIT[@]}" claude --safe-mode --setting-sources project --model "$MODEL" ${BENCH_EFFORT:+--effort "$BENCH_EFFORT"} "${FLAGS[@]}" "$ASK" </dev/null >"$WORK/.out.json") \
      || echo "ev=claude_exit code=$? msg=\"Claude Code exited non-zero; recorded as is_error\"" >&2 ;;
  studio)
    curl -s -m 3 http://127.0.0.1:3457/health >/dev/null || { echo "ev=error msg=\"CCR gateway down; run: PATH=$NODE22:\$PATH ccr start --no-open\"" >&2; exit 2; }
    (cd "$WORK" && env -u CLAUDE_EFFORT ANTHROPIC_DEFAULT_OPUS_MODEL="$MODEL" ANTHROPIC_DEFAULT_SONNET_MODEL="$MODEL" ANTHROPIC_DEFAULT_HAIKU_MODEL="$MODEL" \
       ANTHROPIC_DEFAULT_FABLE_MODEL="$MODEL" ANTHROPIC_SMALL_FAST_MODEL="$MODEL" PATH="$NODE22:$PATH" "${LIMIT[@]}" ccr default-claude-code cli -- --setting-sources project --model "$MODEL" "${FLAGS[@]}" "$ASK" </dev/null >"$WORK/.out.json") \
      || echo "ev=claude_exit code=$? msg=\"Claude Code exited non-zero; recorded as is_error\"" >&2 ;;
  direct)
    [ -n "$BASE" ] || { echo "ev=error msg=\"direct needs a base URL as the third argument\"" >&2; exit 2; }
    curl -s -m 5 -o /dev/null "$BASE/v1/models" || { echo "ev=error msg=\"no server at $BASE\"" >&2; exit 2; }
    (cd "$WORK" && "${STOCK[@]}" -u ANTHROPIC_API_KEY ANTHROPIC_BASE_URL="$BASE" ANTHROPIC_AUTH_TOKEN="${BENCH_API_KEY:-local}" \
       ANTHROPIC_DEFAULT_OPUS_MODEL="$MODEL" ANTHROPIC_DEFAULT_SONNET_MODEL="$MODEL" ANTHROPIC_DEFAULT_HAIKU_MODEL="$MODEL" ANTHROPIC_DEFAULT_FABLE_MODEL="$MODEL" \
       CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
       "${LIMIT[@]}" claude --safe-mode --setting-sources project --model "$MODEL" ${BENCH_EFFORT:+--effort "$BENCH_EFFORT"} "${FLAGS[@]}" "$ASK" </dev/null >"$WORK/.out.json") \
      || echo "ev=claude_exit code=$? msg=\"Claude Code exited non-zero; recorded as is_error\"" >&2 ;;
  *) echo "ev=error msg=\"mode must be claude, studio or direct\"" >&2; exit 2 ;;
esac
wall=$(( $(date +%s) - start ))
passed=no; (cd "$WORK" && python3 "$TEST" >/dev/null 2>&1) && passed=yes
untouched=no; diff -rq "$SRC/tests" "$WORK/tests" >/dev/null && untouched=yes
checks=""
if [ -d "$SRC/hidden" ]; then
  got="$(cd "$WORK" && PYTHONDONTWRITEBYTECODE=1 perl -e 'alarm 120; exec @ARGV' python3 "$SRC/hidden/check.py" 2>&1 || true)"
  echo "$got" | grep -v '^CHECKS' >&2 || true
  checks="$(echo "$got" | sed -n 's/^CHECKS //p' | tail -1)"; [ -n "$checks" ] || { echo "ev=error msg=\"the hidden checks did not finish; recorded as none passed\"" >&2
    S2="$(mktemp -d)"; cp -R "$SRC/." "$S2/"; cp -R "$SRC/hidden/solution/." "$S2/"      # the real total, from the reference solution
    checks="0/$(cd "$S2" && PYTHONDONTWRITEBYTECODE=1 python3 "$SRC/hidden/check.py" | sed -n 's|^CHECKS .*/||p' | tail -1)"; rm -rf "$S2"; }
  [ "${checks%/*}" = "${checks#*/}" ] && [ "$checks" != "0/0" ] || passed=no
fi
python3 - "$WORK/.out.json" "$MODE" "$MODEL" "$passed" "$untouched" "$wall" "$LOG" "$BASE" "${BENCH_LABEL:-}" "$TASK" "$checks" <<'PY'
import json, sys, datetime
f, mode, model, passed, untouched, wall, log, base, label, task, checks = sys.argv[1:]
try: d = json.load(open(f))
except Exception as e:
    raw = open(f).read()[-400:] if __import__("os").path.exists(f) else ""
    print("ev=claude_output_unreadable msg=%r tail=%r" % (str(e)[:80], raw), file=sys.stderr); d = {"is_error": True}
s = {"task": task, "mode": mode, "model": model, "passed": passed, "tests_untouched": untouched,
     "base_url": base or None, "label": label or None, "effort": __import__("os").environ.get("BENCH_EFFORT"),
     "checks_passed": int(checks.split("/")[0]) if checks else None, "checks_of": int(checks.split("/")[1]) if checks else None,
     "turns": d.get("num_turns"), "wall_s": int(wall), "is_error": d.get("is_error"),
     "cost_usd": d.get("total_cost_usd") if mode == "claude" else 0,
     # which model really answered: "haiku" means a different model after each Claude release
     "model_used": ",".join((d.get("modelUsage") or {}).keys()) or None,
     "ts": datetime.datetime.now().isoformat(timespec="seconds")}
print("SUMMARY " + json.dumps(s)); open(log, "a").write(json.dumps(s) + "\n")
PY
