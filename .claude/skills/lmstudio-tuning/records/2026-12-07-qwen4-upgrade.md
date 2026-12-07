# 2026-12-07 — Qwen4-35B-A3B as the Studio's default, and how it compares with stock Claude

**Status:** in progress. Fit and baseline done; the swap test is waiting on a time agreed with Omar.

**Hypothesis:** Qwen4-35B-A3B (released 2026-12-03) beats qwen3.6-35b-a3b-mtp on quality for
agent turns and extraction at an acceptable speed cost, and fits the Studio's memory rules.

## Fit (measured)
| | |
|---|---|
| Official builds | `Qwen/Qwen4-35B-A3B` (BF16 113.6 GB), `-FP8` (60.2 GB); `lmstudio-community` GGUF Q4_K_M 36.1 / Q6_K 51.3 / Q8_0 60.0 GB; MLX 4bit 32.1 / 6bit 46.0 / 8bit 59.9 GB (`scripts/find-builds.sh Qwen4`) |
| Downloaded | `qwen4-35b-a3b` = lmstudio-community Q4_K_M GGUF, 36.98 GB; `lms ls` shows arch `qwen4exp` |
| Estimate | 39.78 GiB at `-c 131072 --parallel 4`; 37.63 GiB at `-c 65536 --parallel 2` |
| Wired now | ~36 GiB (kept 35B + embedder). 36 + 39.8 > 72 GiB limit → cannot sit next to the kept 35B; test = swap |
| Q6_K / Q8 | Q6_K (51 GB file) would need the kept 35B gone for good and leaves little room; Q8 does not fit |
| Engines | LM Studio 0.4.29, llama.cpp 2.83.0, MLX 1.15.2. Whether the engine *runs* qwen4exp is only proven by a real load |

## Speed (baseline, same day)
```
{"model": "qwen3.6-35b-a3b-mtp", "label": "baseline-2026-12-07", "prompt_file": "agent-turn.md", "max_tokens": 1024, "extra": {"reasoning_effort": "none"}, "nocache": true, "median_ttft_s": 0.28, "median_prefill_tps": 1128.4, "median_decode_tps": 143.8}
{"model": "qwen3.6-35b-a3b-mtp", "label": "baseline-2026-12-07", "prompt_file": "kg-extract.md", "max_tokens": 1024, "extra": {"reasoning_effort": "none"}, "nocache": true, "median_ttft_s": 0.26, "median_prefill_tps": 933.7, "median_decode_tps": 158.9}
```
Wall per answer: agent-turn ~2.1 s, kg-extract ~3.7 s.

## Claude reference (stock Claude Code, safe mode, no tools; `scripts/claude-ref.sh`)
| model | prompt | median wall s | median output tokens | cost for the runs |
|---|---|---|---|---|
| claude-haiku-5-5 | agent-turn (n=3) | ~6–11 | 1180–1712 | $0.004 |
| claude-haiku-5-5 | kg-extract (n=3) | 11.2 | 2405 | $0.006 |
| claude-sonnet-5-5 | agent-turn (n=3) | 6.5 | 781 | $0.039 |
| claude-sonnet-5-5 | kg-extract (n=3) | 9.8 | 1462 | $0.056 |

Claude's wall time includes the network and Claude Code's own system prompt; it is "Claude as
shipped", not a raw API call. Answers saved under `records/out/*claude_*` for scoring.

## Configs to test in the swap window (one lever at a time)
| id | model | engine/quant | load flags | notes |
|---|---|---|---|---|
| A | qwen3.6-35b-a3b-mtp | GGUF Q4 | -c 131072 --parallel 4 | today's default (baseline above) |
| B | qwen4-35b-a3b | GGUF Q4_K_M | -c 131072 --parallel 4 | same flags as A |
| C | qwen4-35b-a3b | GGUF Q4_K_M | B + --speculative-draft-mtp | only if the research says llama.cpp uses Qwen4's MTP head |
| D | Qwen4 MLX 4bit | MLX | -c 131072 --parallel 4 | only with A unloaded; crash rule |

## Quality (0–3 each, per prompt) — to fill after the swap
| model | prompt | correctness | format | no-halluc. | tool-call | notes |
|---|---|---|---|---|---|---|

## Decision
Pending. Switch = add qwen4-35b-a3b to `automation-hub/scripts/lmstudio/models.conf` in place
of the 35B, plus the CCR default. Re-test when: LM Studio / engine upgrade, a Qwen4 27B or
smaller official release.
