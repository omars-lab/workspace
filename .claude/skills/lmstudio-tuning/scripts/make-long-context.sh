#!/usr/bin/env bash
# make-long-context.sh — build a long-context test prompt from local docs, with one planted fact
# near the start and a question about it at the end (a "needle"). The prompt is built, not
# committed, because the source docs are the user's own and may describe private setups.
#
#   scripts/make-long-context.sh <out-file> <target-chars> <doc> [doc...]
#   e.g. scripts/make-long-context.sh /tmp/long.md 120000 ~/Workspace/git/automation-hub/docs/*.md
#
# ~4 characters per token, so 120000 chars ≈ 30K tokens. Docs repeat in order until the target
# is reached. The answer key: the model must answer "drawer 7" and "Wednesday".
set -euo pipefail
OUT="${1:?out file}"; TARGET="${2:?target characters}"; shift 2
[ "$#" -gt 0 ] || { echo "ev=error msg=\"give at least one doc\"" >&2; exit 2; }
python3 - "$OUT" "$TARGET" "$@" <<'PY'
import sys
out, target, docs = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
texts = [open(d, encoding="utf-8", errors="replace").read() for d in docs]
needle = ("\n\nNOTE FOR THE TEST: the spare key to the server cupboard is in drawer 7, "
          "and the cupboard is cleaned every Wednesday.\n\n")
body, i = [], 0
while sum(map(len, body)) < target:
    body.append(f"\n\n===== document {i+1} =====\n\n" + texts[i % len(texts)]); i += 1
body.insert(1, needle)  # after the first document, near the start
q = ("\n\n===== question =====\n\nUsing only the documents above: where is the spare key to the "
     "server cupboard, and on which day is the cupboard cleaned? Answer in one sentence.\n")
open(out, "w").write("".join(body) + q)
print(f"ev=built out={out} chars={len(''.join(body)) + len(q)} docs_used={i}")
PY
