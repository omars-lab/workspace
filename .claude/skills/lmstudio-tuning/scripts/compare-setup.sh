#!/usr/bin/env bash
# compare-setup.sh — measure one serving setup (a server + a loaded model) the same way every time,
# so different servers (LM Studio, llama-server, ...) can be compared. Thinking is asked off,
# unless BENCH_EXTRA gives another level (e.g. '{"reasoning_effort":"low"}').
#
#   scripts/compare-setup.sh <base-url> <model> <label> <long-prompt.md>
#   e.g. scripts/compare-setup.sh http://192.168.1.131:8089 qwen3.6 serving-C-llama-b13056 /path/long.md
#
# Steps (each also lands in records/bench-log.jsonl via bench.sh):
#   0. one throwaway request (loads/warms the model; bench.sh's cold check only knows LM Studio)
#   1. writing speed: prompts/kg-extract.md x3, fresh each time -> median decode tok/s
#   2. long prompt, first read: <long-prompt> with a fresh nonce -> seconds to first word
#   3. long prompt, read again: the same document with only the final question changed, right
#      after priming with the original -> seconds to first word when the start is reusable
#   4. four at once: 4 fresh kg-extract requests started together -> total seconds AND total tokens
#      (compare setups on seconds; tok/s alone rewards a server that writes longer answers)
# Answers are saved to one folder per run outside git (run-dir.sh: iCloud tuning/<UTC time>-<label>,
# or BENCH_OUT), so their length and thinking can be checked; the COMPARE line names it as out_dir.
# The long prompt is built by make-long-context.sh from local docs and is never committed.
# Prints one COMPARE line and appends it to records/bench-log.jsonl.
set -euo pipefail
BASE="${1:?base-url}"; MODEL="${2:?model}"; LABEL="${3:?label}"; LONG="${4:?long prompt file}"
HERE="$(cd "$(dirname "$0")" && pwd)"; P="$HERE/../prompts"; LOG="$HERE/../records/bench-log.jsonl"
[ -f "$LONG" ] || { echo "ev=error msg=\"no long prompt at $LONG; build it with make-long-context.sh\"" >&2; exit 2; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
# thinking off unless the caller says otherwise (a model that cannot stop thinking is measured at "low")
NOTHINK='{"reasoning_effort":"none"}'
export LMS_URL="$BASE" BENCH_LABEL="$LABEL" BENCH_EXTRA="${BENCH_EXTRA:-$NOTHINK}" BENCH_OUT="${BENCH_OUT:-$(. "$HERE/run-dir.sh"; tuning_run_dir "$LABEL")}"
grep -q "===== question =====" "$LONG" || { echo "ev=error msg=\"long prompt has no '===== question =====' line\"" >&2; exit 2; }
sed '/===== question =====/q' "$LONG" > "$TMP/variant.md"
printf '\nUsing only the documents above: which day of the week is the server cupboard cleaned? Answer in one word.\n' >> "$TMP/variant.md"
b() { "$HERE/bench.sh" "$MODEL" "$@" | tee "$TMP/last.txt" | grep '^SUMMARY' | sed 's/^SUMMARY //' | tee -a "$LOG"; }
field() { python3 -c "import json,sys; print(json.loads(sys.argv[1]).get(sys.argv[2]))" "$1" "$2"; }

echo "ev=step n=0 msg=warmup" >&2; "$HERE/bench.sh" "$MODEL" 1 "$P/kg-extract.md" 64 >/dev/null
echo "ev=step n=1 msg=decode" >&2; S1=$(BENCH_NOCACHE=1 b 3 "$P/kg-extract.md" 1024)
# per answer: answer length and wall seconds (tok/s alone hides a server that writes longer answers);
# thinking is checked from the saved reasoning text, not only the usage field (llama-server may omit it)
D1=$(grep -v '^SUMMARY' "$TMP/last.txt" | python3 -c "
import json,sys,statistics,os
r=[json.loads(l) for l in sys.stdin if l.strip()]
think=max(len(json.load(open(os.path.join(sys.argv[1],x['out']))).get('reasoning') or '') for x in r)
print(statistics.median(x['completion_tokens'] for x in r), statistics.median(x['wall_s'] for x in r), think)" "$BENCH_OUT")
echo "ev=step n=2 msg=long_fresh" >&2; S2=$(BENCH_NOCACHE=1 b 1 "$LONG" 200)
echo "ev=step n=3 msg=long_reuse" >&2; b 1 "$LONG" 200 >/dev/null; S3=$(b 1 "$TMP/variant.md" 200)
echo "ev=step n=4 msg=four_at_once" >&2
t0=$(python3 -c 'import time; print(time.time())')
for i in 1 2 3 4; do (BENCH_NOCACHE=1 "$HERE/bench.sh" "$MODEL" 1 "$P/kg-extract.md" 1024 > "$TMP/par$i.txt") & done; wait
t1=$(python3 -c 'import time; print(time.time())')
AGG=$(cat "$TMP"/par*.txt | grep -v '^SUMMARY' | python3 -c "
import json,sys; t0,t1=float(sys.argv[1]),float(sys.argv[2]); r=[json.loads(l) for l in sys.stdin if l.strip()]
print(round(sum(x['completion_tokens'] for x in r)/(t1-t0),1), round(t1-t0,1), len(r), sum(x['completion_tokens'] for x in r))" "$t0" "$t1")
python3 - "$LABEL" "$MODEL" "$BASE" "$S1" "$S2" "$S3" "$AGG" "$D1" "$LOG" <<'PY'
import json, sys, datetime
label, model, base, s1, s2, s3, agg, d1, log = sys.argv[1:]
s1, s2, s3 = json.loads(s1), json.loads(s2), json.loads(s3)
tps, wall, n, toks = agg.split(); ans_tok, ans_wall, think_chars = d1.split()
out = {"compare": label, "model": model, "base_url": base, "ts": datetime.datetime.now().isoformat(timespec="seconds"),
       "decode_tps": s1["median_decode_tps"], "answer_tokens_median": float(ans_tok), "answer_wall_s_median": float(ans_wall),
       "max_reasoning_chars": int(think_chars),
       "long_prompt_tokens": s2["prompt_tokens"], "long_fresh_ttft_s": s2["median_ttft_s"],
       "long_fresh_prefill_tps": s2["median_prefill_tps"], "long_reuse_ttft_s": s3["median_ttft_s"],
       "four_at_once_tps": float(tps), "four_at_once_wall_s": float(wall), "four_at_once_n": int(n),
       "four_at_once_tokens": int(toks), "out_dir": __import__("os").path.basename(__import__("os").environ.get("BENCH_OUT","").rstrip("/"))}
print("COMPARE " + json.dumps(out)); open(log, "a").write(json.dumps(out) + "\n")
PY
