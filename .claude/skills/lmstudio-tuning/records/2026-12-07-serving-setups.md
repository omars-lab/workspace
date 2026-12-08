# Serving setups: LM Studio vs llama-server (2026-12-07)

**Full design, Claude Code findings and decision:** `automation-hub/docs/local-model-serving-design.md`.
Window 19:12–19:26 (Omar's go). llama-server b13056 (llama.cpp's official Mac build), same GGUF
files, `-c 131072 -np 4 --kv-unified -ngl 999 -fa on --reasoning off`. Measured with
`scripts/compare-setup.sh`; the `COMPARE` lines are in `bench-log.jsonl` (labels `serving-*`).

| Setup | Writing speed (tok/s) | Long prompt, first read (40,600 tokens) | Long prompt, read again, new question | Four at once: seconds to finish all four (tokens written) | Claude Code bug fix |
|---|---|---|---|---|---|
| **A** LM Studio 2.83 + Qwen3.6 (MTP) — today | 155–162 | 36.6–36.7 s | 0.78–0.84 s | 10.0–11.6 s (2,264–2,446) | via the router: passed, 7 turns, 29–32 s (two earlier runs) |
| **C** llama-server + Qwen3.6 | 97 | 33.9 s | 0.83 s | 15.1 s (~2,850) | direct: passed, 10 turns, 36 s |
| **C+** llama-server + Qwen3.6 + MTP | **172** | 36.8 s | 0.81 s | 11.6 s (~2,970) | direct: passed, 12 turns, 33 s |
| **B** LM Studio 2.86.1 + Qwen4 | 75 (95–102 with MTP) | not measured | not measured | not measured | via the router: passed, 12 turns, 65 s |
| **D** llama-server + Qwen4 | 77 | **30.9 s** | **0.53 s** | 18.0 s (~3,020) | **fails direct**: see below |
| **D+** llama-server + Qwen4 + MTP (old file) | 112 | 33.3 s | 0.59 s | 16.1 s (~2,950) | not run (same failure) |

**Fastest: about a tie between C+ and today's A.** C+ writes a little faster per token (172
against A's 155–162, one run, and MTP's gain depends on the text it writes). But in the four-at-once
test it took 11.6 s, the slow end of A's 10.0–11.6 s, because its answers were ~25% longer for the
same four prompts (its answers weren't saved, so why is not known). What a person waits for is
seconds per answer, and there the two are level. Reading long prompts is the same.
*(Corrected 2026-12-07: the first version of this doc said C+ was 8% faster and got "12% more
done" four at once; that compared tokens per second, which rewards longer answers.)* Qwen4 reads long
prompts fastest (31–33 s), but writes slower than Qwen3.6 on any server.

**Recommendation:** stay on LM Studio day to day (C+ ties A on seconds per answer, long prompts
the same); use llama-server in upgrade windows when LM Studio's engine lags. Omar decides.
