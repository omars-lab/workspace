#!/usr/bin/env bash
# claude-ref.sh — run the same fixed prompt through stock Claude ("out of the box": Claude Code in
# safe mode, no CLAUDE.md, skills, hooks, plugins or tools) so a local model has a reference point.
# Prints one JSON line per run + a SUMMARY line, appends the SUMMARY to records/bench-log.jsonl,
# and saves each answer in the same shape bench.sh uses so both can be scored by hand side by side.
#
#   scripts/claude-ref.sh <model-alias-or-id> [runs=3] [prompt-file]
#   e.g. scripts/claude-ref.sh haiku 3 ../prompts/kg-extract.md
#   BENCH_LABEL=claude-ootb   BENCH_OUT=<dir> (default: a new run folder from run-dir.sh, outside git)
#   BENCH_EFFORT=low|medium|high|xhigh|max  (unset = Claude's own default; CLAUDE_EFFORT from the calling session is stripped)
#
# Uses your Claude subscription login through the claude CLI; no API key needed. The numbers are
# wall time and the CLI's own cost estimate. Claude's tok/s is not comparable to local decode tok/s
# (network, server batching), so compare QUALITY scores and WALL time per answer, not tok/s.
set -euo pipefail
MODEL="${1:?model alias (haiku|sonnet|opus|fable) or full id}"; RUNS="${2:-3}"; PROMPT_FILE="${3:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -z "$PROMPT_FILE" ] && PROMPT_FILE="$HERE/../prompts/agent-turn.md"
[ -f "$PROMPT_FILE" ] || { echo "ev=error msg=\"no prompt file: $PROMPT_FILE\"" >&2; exit 2; }
command -v claude >/dev/null || { echo "ev=error msg=\"claude CLI not on PATH; install Claude Code\"" >&2; exit 2; }
OUT="${BENCH_OUT:-$(. "$HERE/run-dir.sh"; tuning_run_dir "${BENCH_LABEL:-claude-ootb}-$MODEL")}"; LOG="$HERE/../records/bench-log.jsonl"
mkdir -p "$OUT"
# Run from an empty folder so no project CLAUDE.md or settings are picked up.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

python3 - "$MODEL" "$RUNS" "$PROMPT_FILE" "$OUT" "$LOG" "${BENCH_LABEL:-claude-ootb}" "$WORK" "${BENCH_EFFORT:-}" <<'PY'
import json, sys, subprocess, time, statistics, datetime, os, re
model, runs, pf, outdir, log, label, work, effort = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6], sys.argv[7], sys.argv[8]
prompt = open(pf).read()
res = []
for i in range(runs):
    t0 = time.time()
    cmd = ["claude", "-p", "--safe-mode", "--setting-sources", "project", "--tools", "", "--model", model,
           "--output-format", "json", "--no-session-persistence"]
    if effort: cmd += ["--effort", effort]
    # stdin=DEVNULL: claude -p appends piped stdin to the prompt, and this script's own stdin
    # (the heredoc) leaked into the first runs on 2026-12-07 ("the pasted benchmark script ...").
    # Strip the calling session's own CLAUDE_EFFORT so "default" really is Claude's default.
    # --setting-sources project skips the user's own settings, which pin models, effort and an advisor.
    env = {k: v for k, v in os.environ.items() if k not in ("CLAUDE_EFFORT", "CLAUDE_CODE_EFFORT_LEVEL", "ANTHROPIC_MODEL", "ANTHROPIC_SMALL_FAST_MODEL") and not k.startswith("ANTHROPIC_DEFAULT_")}
    p = subprocess.run(cmd + [prompt], cwd=work, capture_output=True, text=True, timeout=600,
                       stdin=subprocess.DEVNULL, env=env)
    wall = time.time() - t0
    if p.returncode != 0:
        print(f'ev=claude_error run={i+1} code={p.returncode} msg="{p.stderr.strip()[:200]}"', file=sys.stderr); sys.exit(1)
    d = json.loads(p.stdout)
    u = d.get("usage") or {}
    r = {"run": i + 1, "wall_s": round(wall, 2), "api_s": round((d.get("duration_api_ms") or 0) / 1000, 2),
         "input_tokens": u.get("input_tokens"), "output_tokens": u.get("output_tokens"),
         "cost_usd": d.get("total_cost_usd"), "model_used": ",".join((d.get("modelUsage") or {}).keys()) or model}
    fn = "%s-claude_%s-%s-r%d.json" % (datetime.datetime.now().strftime("%Y%m%dT%H%M%S"), re.sub(r"[^A-Za-z0-9.-]+", "_", model),
                                       os.path.basename(pf).rsplit(".", 1)[0], i + 1)
    json.dump({"model": "claude:" + model, "label": label, "effort": effort or "default", "prompt_file": pf, "metrics": r,
               "content": d.get("result", ""), "reasoning": "", "tool_calls": []}, open(os.path.join(outdir, fn), "w"), indent=1)
    r["out"] = fn
    print(json.dumps(r)); res.append(r)
med = lambda k: round(statistics.median([r[k] for r in res if r.get(k) is not None]), 2) if any(r.get(k) is not None for r in res) else None
s = {"provider": "claude", "model": "claude:" + model, "effort": effort or "default", "stdin": "devnull", "model_used": res[-1]["model_used"], "label": label,
     "ts": datetime.datetime.now().isoformat(timespec="seconds"), "runs": runs, "prompt_file": os.path.basename(pf),
     "median_wall_s": med("wall_s"), "median_api_s": med("api_s"), "median_output_tokens": med("output_tokens"),
     "total_cost_usd": round(sum(r["cost_usd"] or 0 for r in res), 4), "out_dir": os.path.basename(outdir.rstrip("/"))}
print("SUMMARY " + json.dumps(s))
open(log, "a").write(json.dumps(s) + "\n")
PY
