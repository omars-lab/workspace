#!/usr/bin/env bash
# real-task.sh — run one real agentic task (fix a bug until the tests pass) on stock Claude or on
# the local model through CCR, in a fresh copy of prompts/realtask-invoice/, and report whether it
# passed, whether the tests were left alone, turns, wall time and cost. SKILL.md section 6 step 5.
#
#   scripts/real-task.sh claude <haiku|sonnet|opus|fable>
#   scripts/real-task.sh studio <lm-studio-model-key>      e.g. qwen3.6-35b-a3b-mtp
#
# studio needs the CCR gateway up (`ccr start --no-open` under Node 22) and the model loaded.
# Appends one JSON line to records/bench-log.jsonl.
set -euo pipefail
MODE="${1:?claude|studio}"; MODEL="${2:?model}"
HERE="$(cd "$(dirname "$0")" && pwd)"; SRC="$HERE/../prompts/realtask-invoice"
LOG="$HERE/../records/bench-log.jsonl"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp -R "$SRC/." "$WORK/"
ASK="Make the tests pass: python3 tests/test_invoice.py. Do not edit the tests."
FLAGS=(-p --permission-mode acceptEdits --allowedTools "Read" "Edit" "Bash(python3 tests/test_invoice.py)"
       --output-format json --no-session-persistence)
NODE22="$(ls -d "$HOME"/.nvm/versions/node/v22* 2>/dev/null | tail -1)/bin"
start=$(date +%s)
case "$MODE" in
  claude) (cd "$WORK" && env -u CLAUDE_EFFORT claude --safe-mode --model "$MODEL" "${FLAGS[@]}" "$ASK" </dev/null >"$WORK/.out.json") ;;
  studio)
    curl -s -m 3 http://127.0.0.1:3457/health >/dev/null || { echo "ev=error msg=\"CCR gateway down; run: PATH=$NODE22:\$PATH ccr start --no-open\"" >&2; exit 2; }
    (cd "$WORK" && env -u CLAUDE_EFFORT PATH="$NODE22:$PATH" ccr default-claude-code cli -- --model "$MODEL" "${FLAGS[@]}" "$ASK" </dev/null >"$WORK/.out.json") ;;
  *) echo "ev=error msg=\"mode must be claude or studio\"" >&2; exit 2 ;;
esac
wall=$(( $(date +%s) - start ))
passed=no; (cd "$WORK" && python3 tests/test_invoice.py >/dev/null 2>&1) && passed=yes
untouched=no; diff -rq "$SRC/tests" "$WORK/tests" >/dev/null && untouched=yes
python3 - "$WORK/.out.json" "$MODE" "$MODEL" "$passed" "$untouched" "$wall" "$LOG" <<'PY'
import json, sys, datetime
f, mode, model, passed, untouched, wall, log = sys.argv[1:]
d = json.load(open(f))
s = {"task": "realtask-invoice", "mode": mode, "model": model, "passed": passed, "tests_untouched": untouched,
     "turns": d.get("num_turns"), "wall_s": int(wall),
     "cost_usd": d.get("total_cost_usd") if mode == "claude" else 0,
     "ts": datetime.datetime.now().isoformat(timespec="seconds")}
print("SUMMARY " + json.dumps(s)); open(log, "a").write(json.dumps(s) + "\n")
PY
