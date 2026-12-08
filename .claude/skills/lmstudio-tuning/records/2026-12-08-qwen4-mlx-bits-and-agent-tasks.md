# Qwen4 MLX at 4, 6 and 8 bits on oMLX, and three Claude Code tasks (2026-12-08)

**Question.** The 4-bit MLX Qwen4 on oMLX found fewer facts than the 4-bit GGUF on llama-server
(about 27 against 30.3 of 34). Does a 6- or 8-bit MLX file close that gap and keep oMLX's speed? And
one bug fix was too little to judge agent speed, so: how do the setups do on three tasks?

**Setup.** oMLX 0.8.5 prebuilt wheel (native kernels on), `mlx-community/Qwen4-35B-A3B-{4,6,8}bit`,
served on port 1234 under the router's model name, thinking off through the router. New tasks:
`prompts/realtask-csvreport/` (bugs across two files) and `prompts/realtask-schedule/` (a missing
function), run with `REALTASK=<task> scripts/real-task.sh`. Baseline (LM Studio, Qwen 3.6) and Claude
Haiku run the same day. Raw answers: iCloud `CloudDesktop/data/tuning/2026-12-08T16*`.

## Speed (compare-setup.sh)

| Build | Decode tok/s | s per answer | 40.6K prompt fresh | reused | four at once | memory peak |
|---|---|---|---|---|---|---|
| 4-bit | 162.8 | 4.19 | 18.9 s | 2.1 s | 8.6 s | 33 GiB |
| 6-bit | 131.6 | 6.19 | 19.6 s | 0.44 s | 14.1 s | 46 GiB |
| 8-bit | 123.5 | 7.36 | 19.2 s | 0.44 s | 13.2 s | 59 GiB |

## Extraction (score-extraction.py, 4 texts x 3 runs)

| Build | Facts found of 34 | Made up per 4 texts | Bare JSON |
|---|---|---|---|
| 4-bit | 27.0 | 1.33 | 0% |
| 6-bit | **31.3** | **0.33** | 0% |
| 8-bit | 30.3 | 1.0 | 25% |

For reference: Qwen 3.6 LM Studio 26.0 / 3.0; Qwen4 4-bit GGUF llama-server 30.3 / 0.33; Haiku
31.3 / 0.83; Sonnet 33.7 / 0.5.

## Claude Code tasks (seconds per run; all passed, tests untouched)

| Setup | Runs | invoice | csvreport | schedule |
|---|---|---|---|---|
| LM Studio, Qwen 3.6 | 3 | 28, 37, 39 | 37, 45, 49 | 29, 34, 34 |
| oMLX, Qwen4 4-bit | 3 | 30, 30, 32 | 26, 26, 26 | 28, 28, 85 (18 turns) |
| oMLX, Qwen4 6-bit | 2 | 29, 30 | 28, 33 | 33, 44 |
| oMLX, Qwen4 8-bit | 2 | 29, 36 | 31, 38 | 32, 47 |
| Claude Haiku | 2 | 24, 26 | 30, 32 | 26, 35 |

## Decision

6-bit is the best local build found so far: Haiku-level fact finding, the fewest made-up facts, the
19 s long-prompt read, and agent tasks about as fast as today's setup. Costs: 6.2 s per single answer
against 3.8–4.0, and 46 GiB against about 26. 8-bit buys nothing over 6-bit. The switch itself is
Omar's call (automation-hub backlog). Re-test when oMLX or the Qwen4 MLX files update.
