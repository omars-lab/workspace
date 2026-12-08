# Serving setups: LM Studio vs llama-server (2026-12-07)

**Full design, Claude Code findings and decision:** `automation-hub/docs/local-model-serving-design.md`.
Window 19:12–19:26 (Omar's go). llama-server b13056 (llama.cpp's official Mac build), same GGUF
files, `-c 131072 -np 4 --kv-unified -ngl 999 -fa on --reasoning off`. Measured with
`scripts/compare-setup.sh`; the `COMPARE` lines are in `bench-log.jsonl` (labels `serving-*`).

| Setup | Writing speed (tok/s) | Long prompt, first read (40,600 tokens) | Long prompt, read again, new question | Four at once (total tok/s) | Claude Code bug fix |
|---|---|---|---|---|---|
| **A** LM Studio 2.83 + Qwen3.6 (MTP) — today | 159 | 36.7 s | 0.78 s | 229 | via the router: passed, 7 turns, 29–32 s (two earlier runs) |
| **C** llama-server + Qwen3.6 | 97 | 33.9 s | 0.83 s | 189 | direct: passed, 10 turns, 36 s |
| **C+** llama-server + Qwen3.6 + MTP | **172** | 36.8 s | 0.81 s | **256** | direct: passed, 12 turns, 33 s |
| **B** LM Studio 2.86.1 + Qwen4 | 75 (95–102 with MTP) | not measured | not measured | not measured | via the router: passed, 12 turns, 65 s |
| **D** llama-server + Qwen4 | 77 | **30.9 s** | **0.53 s** | 168 | **fails direct**: see below |
| **D+** llama-server + Qwen4 + MTP (old file) | 112 | 33.3 s | 0.59 s | 184 | not run (same failure) |

**Fastest: C+**, llama-server with Qwen3.6 and MTP. It writes 8% faster than today's setup and
gets 12% more done with four requests at once; reading long prompts is the same. Qwen4 reads long
prompts fastest (31–33 s), but writes slower than Qwen3.6 on any server.

**Recommendation:** stay on LM Studio day to day (C+ is only 8–12% faster, long prompts the
same); use llama-server in upgrade windows when LM Studio's engine lags. Omar decides.
