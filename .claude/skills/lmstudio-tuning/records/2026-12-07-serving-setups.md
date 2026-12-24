# Serving setups: LM Studio vs llama-server (2026-12-07)

**Full design, Claude Code findings and decision:** `automation-hub/docs/local-model-serving-design.md`.
Window 19:12–19:26 (Omar's go). llama-server b13056 (llama.cpp's official Mac build), same GGUF
files, `-c 131072 -np 4 --kv-unified -ngl 999 -fa on --reasoning off`. Measured with
`scripts/compare-setup.sh`; the `COMPARE` lines are in `bench-log.jsonl` (labels `serving-*`).

| Setup | Writing speed (tok/s) | Long prompt, first read (40,600 tokens) | Long prompt, read again, new question | Four at once: seconds to finish all four (tokens written) | Claude Code bug fix |
|---|---|---|---|---|---|
| **A** LM Studio 2.83 + Qwen3.6 (MTP) — today | 155–162 | 36.6–36.7 s | 0.78–0.84 s | 10.0–11.6 s (2,264–2,446) | via the router: passed, 7 turns, 29–32 s (two earlier runs) |
| **C** llama-server + Qwen3.6 | 97 | 33.9 s | 0.83 s | 15.1 s (~2,850) | direct: passed, 10 turns, 36 s |
| **C+** llama-server + Qwen3.6 + MTP (4 runs) | **172–175** | 36.7–36.8 s | 0.76–0.82 s | 10.3–14.1 s (2,539–2,987) | direct: passed, 12 turns, 33 s |
| **B** LM Studio 2.86.1 + Qwen4 | 75 (95–102 with MTP) | not measured | not measured | not measured | via the router: passed, 12 turns, 65 s |
| **D** llama-server + Qwen4 | 77 | **30.9 s** | **0.53 s** | 18.0 s (~3,020) | **fails direct**: see below |
| **D+** llama-server + Qwen4 + MTP (old file) | 112 | 33.3 s | 0.59 s | 16.1 s (~2,950) | not run (same failure) |
| **E0** llama-server + Qwen4, ggml-org's Dec 7 build, no MTP | 74 | 30.2 s | 0.72 s | 18.7 s (3,153) | not run (same failure as D) |
| **E** llama-server + Qwen4, ggml-org's Dec 7 build + its updated MTP file (Q8_0) | **147** | 32.7 s | 0.84 s | 12.2 s (3,153) | direct fails; via the router: passed, 46 s and 40 s |
| **G** oMLX 0.8.5 + Qwen4 MLX 4-bit (mlx-community), 3 runs | 163 (4.2–4.5 s per answer) | 36.0–37.1 s | 0.38–2.35 s | **9.0–9.7 s (2,571–2,754)** | **direct: passed, 7 turns, 33 s** (thinking unverified); via the router: 34 s and 53 s |

**Fastest: a tie, settled in a second window (20:00–20:08) — no reason to switch.** C+ ran three
more times with answers saved. It writes faster per token (172–175 against A's 155–162), but its
answers to the same prompt are 686–788 tokens against A's 559–564, so each answer takes longer
(4.3–4.9 s against 3.8–4.0 s), and four at once took 10.3–14.1 s against 10.0–11.6 s. The extra
tokens are layout, not content: llama-server's answers print the same JSON one field per line,
LM Studio's compactly (different chat-template and sampling defaults). Reading long prompts is the
same. *(Corrected 2026-12-07: the first version of this doc said C+ was 8% faster and got "12% more
done" four at once; that compared tokens per second, which rewards longer answers.)*

**Qwen4 with Qwen's updated MTP file (E) nearly closes its speed gap.** ggml-org (llama.cpp's own
team) published a Dec 7 build with the updated MTP layer as a separate file
(`mtp-Qwen4-35B-A3B-Q8_0.gguf`, loaded with `-md <file> --spec-type draft-mtp`). Its guesses are
accepted 96–99% of the time (the old file: ~69%), and writing speed doubles from 74 to 147 tok/s,
close to Qwen3.6's 155–175. It reads long prompts faster than Qwen3.6 (30–33 s against 37 s).
Its answers are longer still (711 tokens), so per answer it is 5.2 s against Qwen3.6's 3.8–4.9 s.
It still can't be reached by Claude Code directly on llama-server (the template problem below).

**Recommendation:** stay on LM Studio day to day (C+ ties A on seconds per answer, long prompts
the same); use llama-server in upgrade windows when LM Studio's engine lags. Omar decides.

## oMLX window (20:55–21:02)

oMLX 0.8.5 from source (`~/opt/omlx/v0.8.5`, Python 3.12 venv via uv), model
`~/opt/models/mlx/Qwen4-35B-A3B-4bit` (mlx-community, 30 GB). Served on :1234 under the router's
name with `--api-key` (the router's key) and `--memory-guard-gb 60`. Labels in `bench-log.jsonl`:
`serving-G-omlx-0.8.5-qwen4-mlx4bit-run1..3`, `qwen4-mlx4bit-omlx*`; answers in iCloud `tuning/2026-12-08T0255*Z-serving-G-*/`
and `tuning/2026-12-08T025927Z-qwen4-mlx4bit-omlx/`.

Prompt reading did not match the community's ~2,100 tok/s (we got 1,100–1,130), but this install
lacked oMLX's native kernels (`native_kernel_status()`: all five unavailable).
Thinking off works for both `none` and `off` on the chat endpoint. Claude Code works directly and
through the router; thinking off on the direct path is not verified.
Peak wired 43.6 GiB. The stop step missed the server (it runs as `omlx-server`), see the design
doc in automation-hub and `docs/issues/omlx-window-restore.md` there.

## oMLX window 2 (2026-12-08 15:01–15:09): with the native kernels

Prebuilt `omlx-0.8.5-cp312` package (`~/opt/omlx/v0.8.5-wheel`), all five kernels available.
Labels `serving-H-omlx-wheel-{K,K8,K8M}-qwen4-mlx4bit-run*` (K = defaults, K8 = Affine8 KV cache,
K8M = + MTP); answers in iCloud `tuning/2026-12-08T150*Z-serving-H-*` and
`tuning/2026-12-08T150620Z-qwen4-mlx4bit-omlx-wheel-K8M-extract/`.

| Setting | Writing (tok/s) | Per answer | 40K prompt, fresh | Re-read | Four at once |
|---|---|---|---|---|---|
| K (2 runs) | 160.6–163.9 | 4.26 s | **18.9–19.7 s** | 0.39–2.18 s | 9.1–9.8 s |
| K8 (1 run) | 161.7 | 4.36 s | 19.0 s | 0.54 s | 9.1 s |
| K8M (2 runs) | 159.7–164.4 | 4.21–4.35 s | 19.0 s | 0.61–0.73 s | 8.7–10.6 s |

Thinking check on `/v1/messages` (Claude Code's shape): effort "medium" alone, with
`thinking: adaptive`, and with `thinking: enabled` all returned a thinking block (14, 61, 103
chars). Bug fix: direct passed, 9 turns, 43 s; via the router passed, 11 turns, 52 s.
Extraction (K8M, run 1 each): about 2/2/2, 3/2/3, 2/2/2, 2/2/3, the same as window 1.
Peak wired 38.0 GiB; hand-back clean (port free, LM Studio up, 50.2 GiB with both models).
