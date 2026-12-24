#!/usr/bin/env bash
# find-builds.sh — list the trustworthy downloads of a model: repos in the vendor's own Hugging Face
# org and in lmstudio-community (LM Studio's team), with the size of every weight file. Use it to
# size the RAM fit from real files before downloading anything (SKILL.md section 6).
#
#   scripts/find-builds.sh <search> [vendor-org=Qwen]
#   e.g. scripts/find-builds.sh Qwen4            scripts/find-builds.sh gemma-4 google
set -euo pipefail
Q="${1:?search term, e.g. Qwen4}"; VENDOR="${2:-Qwen}"
python3 - "$Q" "$VENDOR" <<'PY'
import json, sys, urllib.request, urllib.parse
q, vendor = sys.argv[1], sys.argv[2]
def get(u):
    with urllib.request.urlopen(u, timeout=30) as r: return json.load(r)
for org in (vendor, "lmstudio-community"):
    repos = get("https://huggingface.co/api/models?" + urllib.parse.urlencode({"author": org, "search": q, "limit": 50}))
    if not repos: print(f"ev=none org={org} search={q}"); continue
    for m in repos:
        rid = m["id"]
        files = get(f"https://huggingface.co/api/models/{rid}/tree/main")
        w = [f for f in files if f["path"].endswith((".gguf", ".safetensors"))]
        total = sum(f.get("size", 0) for f in w) / 1e9
        print(f"{rid}  created={m.get('createdAt','')[:10]}  downloads={m.get('downloads')}  weights_total={total:.1f}GB")
        if any(f["path"].endswith(".gguf") for f in w):
            for f in w: print(f"    {f['path']}  {f.get('size',0)/1e9:.1f}GB")
PY
