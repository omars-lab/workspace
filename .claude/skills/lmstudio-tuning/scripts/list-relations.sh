#!/usr/bin/env bash
# list-relations.sh — print each saved extraction answer's relations as "name - type -> name", so
# it can be scored by eye against prompts/keys.md. Flags answers that are not bare JSON (code
# fence) or that use names instead of ids. Reads bench.sh / claude-ref.sh output files.
#
#   scripts/list-relations.sh <out-file.json> [more...]
#   e.g. scripts/list-relations.sh "$TUNING_DATA"/2026-12-07T*-serving-G*/*-kg-extract-3-r*.json
set -euo pipefail
[ "$#" -gt 0 ] || { echo "usage: $0 <out-file.json>..." >&2; exit 2; }
python3 - "$@" <<'PY'
import json, re, sys, os
for f in sys.argv[1:]:
    d = json.load(open(f)); c = (d.get("content") or "").strip()
    fence = c.startswith("```")
    c = re.sub(r"^```(json)?|```$", "", c).strip()
    m = d.get("metrics") or {}
    head = f"== {os.path.basename(f)}  reasoning_tokens={m.get('reasoning_tokens')} wall_s={m.get('wall_s')}"
    try: g = json.loads(c)
    except Exception as e: print(head, "NOT-JSON", str(e)[:80]); continue
    names = {e["id"]: e["name"] for e in g.get("entities", [])}
    flags = (" FENCE" if fence else "") + (" NAMES-NOT-IDS" if any(r.get("from") not in names for r in g.get("relations", [])) else "")
    print(head + flags)
    for r in g.get("relations", []):
        print("  ", names.get(r.get("from"), r.get("from")), "-", r.get("type"), "->", names.get(r.get("to"), r.get("to")))
PY
