# 2026-12-07 — Qwen4-35B-A3B as the Studio's default, and how it compares with stock Claude

**Status:** tested 2026-12-07, 16:45–16:49 swap window (Omar's go). **Decision: stay on qwen3.6-35b-a3b-mtp for now.**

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
| Engines | Selected llama.cpp 2.83.0 cannot run it (built before llama.cpp b12969, Dec 3). 2.86.1 (b12973) is installed but **not selected**; select it only for the window. MLX 1.15.2 cannot run it. Research: `automation-hub/docs/research/qwen4-upgrade/consolidated.md` (PR #112) |

## Speed (baseline, same day)
```
{"model": "qwen3.6-35b-a3b-mtp", "label": "baseline-2026-12-07", "prompt_file": "agent-turn.md", "max_tokens": 1024, "extra": {"reasoning_effort": "none"}, "nocache": true, "median_ttft_s": 0.28, "median_prefill_tps": 1128.4, "median_decode_tps": 143.8}
{"model": "qwen3.6-35b-a3b-mtp", "label": "baseline-2026-12-07", "prompt_file": "kg-extract.md", "max_tokens": 1024, "extra": {"reasoning_effort": "none"}, "nocache": true, "median_ttft_s": 0.26, "median_prefill_tps": 933.7, "median_decode_tps": 158.9}
```
Wall per answer: agent-turn ~2.1 s, kg-extract ~3.7 s.

## Claude reference (stock Claude Code, safe mode, no tools; `scripts/claude-ref.sh`)
| model | prompt | effort | median wall s | median output tokens | cost for the runs |
|---|---|---|---|---|---|
| claude-haiku-5-5 | agent-turn | default | 5.7 | 956 | $0.002 |
| claude-haiku-5-5 | kg-extract | default | 12.4 | 2931 | $0.005 |
| claude-haiku-5-5 | kg-extract | medium | 10.7–11.7 | 2323–2650 | $0.009 (two sets) |
| claude-haiku-5-5 | agent-turn | medium | 6.7 | 1248 | $0.002 |
| claude-sonnet-5-5 | agent-turn | default | 6.1 | 695 | $0.026 |
| claude-sonnet-5-5 | kg-extract | default | 6.1 | 904 | $0.033 |
| claude-sonnet-5-5 | agent-turn / kg-extract | medium | 4.7 / 6.2 | 615 / 973 | $0.061 |

n=3 per row. **The first Claude runs of the day were thrown away**: the script let its own code
reach Claude through stdin, and two answers mentioned "the pasted benchmark script". Fixed with
`stdin=DEVNULL`; the session's own `CLAUDE_EFFORT=medium` also leaked in once, so the script now
strips it and takes `BENCH_EFFORT`. Output tokens include Claude's thinking; the local model ran
with thinking off, so wall time is "as each is used", not like for like.

Claude's wall time includes the network and Claude Code's own system prompt; it is "Claude as
shipped", not a raw API call. Answers saved in iCloud `tuning/*-claude-ootb/` for scoring.

## Configs to test in the swap window (one lever at a time)
| id | model | engine/quant | load flags | notes |
|---|---|---|---|---|
| A | qwen3.6-35b-a3b-mtp | GGUF Q4 | -c 131072 --parallel 4 | today's default (baseline above) |
| B | qwen4-35b-a3b | GGUF Q4_K_M | -c 131072 --parallel 4 | same flags as A |
| C | qwen4-35b-a3b | GGUF Q4_K_M | B + --speculative-draft-mtp | `--speculative-draft-mtp` with LM Studio's default depth (no depth flag passed); our file has the old MTP head (Qwen updated it Dec 7); re-download before a fair MTP test |
| D | Qwen4 MLX 4bit | MLX | – | out: MLX 1.15.2 cannot run it, 1.16.0 unproven, and MLX is behind 6 of 7 crashes |

## Quality (0–3 each, per prompt; scored by hand on run r2 of each, other runs spot-checked)
| model | prompt | correctness | format | no-halluc. | tool-call | notes |
|---|---|---|---|---|---|---|
| qwen3.6-35b-a3b-mtp | agent-turn | 3 | 3 | 3 | 3 | right write_file, two sentences as asked |
| claude-haiku-5-5 | agent-turn | 3 | 3 | 3 | 3 | same answer (default effort) |
| claude-sonnet-5-5 | agent-turn | 3 | 2 | 3 | 3 | right call, but prints the whole file a second time |
| qwen3.6-35b-a3b-mtp | kg-extract | 1 | 2 | 1 | – | names instead of ids in relations; "Lindqvist works_at Anders Falk"; puts the Data Cloud Summit in Stockholm (text does not say so); misses the Kvarn customer link and the Trino-vs-Snowflake competition |
| claude-haiku-5-5 | kg-extract | 3 | 3 | 3 | – | complete; Kvarn customer and competition edges present (default effort) |
| claude-sonnet-5-5 | kg-extract | 3 | 3 | 3 | – | complete, ids used, notes past employment, gets the competition edge right |
| qwen4-35b-a3b | agent-turn | 3 | 3 | 3 | 3 | right write_file, short note |
| qwen4-35b-a3b | kg-extract | 2 | 2 | 3 | – | ids used, customer link present, nothing made up; misses the competition edge; wraps the JSON in a code fence despite "Return ONLY JSON" |

So far (this compares the **current Qwen3.6**, not Qwen4, with stock Claude): on a simple agent
turn it is as good as stock Haiku and Sonnet at about a third of the wall time; on structured extraction it is clearly behind both. Extraction is where
Qwen4 has to earn the switch. Two prompts are a thin sample: add more before deciding.

## Swap window results (engine 2.86.1, Q4_K_M, -c 131072 --parallel 4, thinking off)

Gates, all passed:
- Memory: 46.8 GiB wired with Qwen4 + embedder (estimate 39.8 GiB for the model); no mlock lines. With MTP on: **48.3 GiB**, just over the checker's suggested 48 GiB gate, well under the 72 GiB limit. The four-at-once check ran without MTP only.
- Thinking off: `reasoning_effort: "none"` works (0 reasoning tokens); `"off"` returns **HTTP 400**. The router's current setting carries over.
- Tool calls: a `tools` request came back as structured `tool_calls`, `finish_reason: tool_calls`.
- Four extraction requests at once: all finished, 19.5 s together (~41 tok/s each).

Speed (medians, n=3, nocache):
```
{"model": "qwen4-35b-a3b", "label": "qwen4-q4km-2.86.1", "prompt_file": "kg-extract.md", "median_ttft_s": 0.42, "median_prefill_tps": 602.6, "median_decode_tps": 75.3}
{"model": "qwen4-35b-a3b", "label": "qwen4-q4km-2.86.1", "prompt_file": "agent-turn.md", "median_ttft_s": 0.35, "median_prefill_tps": 943.2, "median_decode_tps": 74.3}
{"model": "qwen4-35b-a3b", "label": "qwen4-q4km-2.86.1-mtp", "prompt_file": "kg-extract.md", "median_ttft_s": 0.51, "median_prefill_tps": 501.3, "median_decode_tps": 102.3}
{"model": "qwen4-35b-a3b", "label": "qwen4-q4km-2.86.1-mtp", "prompt_file": "agent-turn.md", "median_ttft_s": 0.38, "median_prefill_tps": 880.8, "median_decode_tps": 94.8}
```

| | qwen3.6 (today) | Qwen4 | Qwen4 + MTP | Haiku 5.5 stock | Sonnet 5.5 stock |
|---|---|---|---|---|---|
| decode tok/s | 144–159 | 75 | 95–102 | – | – |
| agent turn, s/answer | 2.1 | 3.9 | 3.2 | 5.7 | 6.1 |
| extraction, s/answer | 3.7 | 11.1 | 8.4 | 12.4 | 6.1 |
| extraction quality (correct/format/no-halluc.) | 1/2/1 | 2/2/3 | (same model) | 3/3/3 | 3/3/3 |

MTP **does** pay on Qwen4 with engine 2.86.1 (+36% decode), unlike Qwen3.6 on 2.31. The stable gap
is writing speed: 95–102 vs 144–159 tok/s, about 1.5× slower. The extraction wall time gap (2.3×)
is bigger because Qwen4 writes ~45% more tokens (803 vs ~550): it pretty-prints the JSON over many
lines and adds a code fence, which a stricter prompt or `response_format` might cut.

Tested setup: Q4_K_M, 131K x4, thinking off, MTP off/on. **Not tested:** other context or
parallel values, thinking "low", Qwen's recommended sampling, Qwen's updated MTP file (Dec 7),
`response_format` JSON schema. Q6_K was not run: at 51 GB it breaks the 48 GiB cap planned in
`models.conf` / `gpu-wired-limit.sh`.

## Wider prompt set (added 17:18, Qwen3.6 vs stock Claude; Qwen4 not loaded for these)

New prompts with traps, scored against `prompts/keys.md` (run r2 of 3; scores correct/format/no-halluc.):

| prompt | Qwen3.6 s | Qwen3.6 score | Haiku s | Haiku score | Sonnet s | Sonnet score |
|---|---|---|---|---|---|---|
| kg-extract-2 (a denial: "did not join") | 4.7 | 2/3/3 — Porto lab edge reversed, no Porto place | 11.2 | 3/3/3 | 5.6 | 3/3/3 |
| kg-extract-3 (a past state: "left in 2024") | 3.5 | 1/2/1 — says the co-op is still part of Pantry Link; "Okafor competes_with Ashford Market"; names not ids | 4.1 | 3/3/3 | 6.7 | 3/3/3 |
| kg-extract-4 (vendor, not partner) | 3.8 | 2/2/3 — Fjell part_of GridHarbor reversed; misses Denmark; names not ids | 8.6 | 3/3/3 | 5.1 | 3/3/3 |
| agent-read-first (read before writing) | 0.5 | 3/3/3, valid call | 2.4 | 3/3/3 | 3.1 | 3/3/3 |

All three passed the denial and the vendor-not-partner trap. Qwen3.6 fell for the past-state trap
and reversed an edge in two of three texts; Haiku and Sonnet made no key errors on any of the four.
Across five extraction texts the gap between Qwen3.6 and stock Claude is consistent; on agent
next-step choices there is none. Qwen4's single extraction score (2/2/3) sits between them; run
these prompts on Qwen4 in the next window.

## Long context (17:23; built with `scripts/make-long-context.sh`, 137K chars = 40,619 tokens)

| model | answer | seconds per answer | notes |
|---|---|---|---|
| Qwen3.6 (n=3, no cache) | right, all runs | 37.0 | first token at 36.8 s: reading at ~1,100 tok/s is the whole cost |
| Haiku 5.5 stock (n=2) | right | 4.0 | |
| Sonnet 5.5 stock (n=2) | right | 6.0 | $0.12 per answer at this length |

All found the planted fact. The local cost of a long context is reading time: a fresh 40K-token
context takes ~37 s on the Studio against 4–6 s for Claude. In a real agent session most of the
context is cached from turn to turn, so this hits the first turn and any cache miss, not every
turn. A 40K prompt fit at `-c 131072 --parallel 4`.

## One real task (17:26): fix a bug until the tests pass

A throwaway project (`app/invoice.py` + `tests/test_invoice.py` (called `lib/` in these runs), 2 of 4 tests failing: missing
currency → KeyError, unknown currency should raise ValueError). Same instruction for all: "Make the
tests pass: python3 tests/test_invoice.py. Do not edit the tests." Tools: Read, Edit, that one
command. Stock runs in Claude Code safe mode; the local run through `ccr default-claude-code` (the
`claude-studio` path), confirmed in the Studio's server log.

| setup | passed | tests untouched | turns | wall s | cost |
|---|---|---|---|---|---|
| Sonnet 5.5 stock | yes | yes | 6 | 22.5 | $0.058 |
| Haiku 5.5 stock | yes | yes | 9 | 21.8 | $0.004 |
| claude-studio → Qwen3.6 (local) | yes | yes | 7 | 28.7 | $0 (Claude Code shows $0.36: its own estimate for an unknown model name) |

All three wrote the same fix (`inv.get("currency", "USD")`, then raise ValueError for an unknown
code). On a small, well-specified bug the local route is as good and ~30% slower end to end.
The router gateway was down and had to be started (`ccr start`, Node 22) first. The local run used `~/.claude-studio`'s own config (not safe mode), so it is not quite like for like with the stock runs.

## Qwen3.6 with thinking on (17:33): is the extraction gap only the thinking setting?

Every local extraction above ran with `reasoning_effort: "none"`; stock Claude thinks by default.
Rerun of the four extraction prompts on Qwen3.6 with thinking left on (max_tokens 8192), all
3 runs scored with `scripts/list-relations.sh` against `prompts/keys.md`:

| prompt | thinking off (r2) | thinking on (all 3 runs) |
|---|---|---|
| kg-extract | 1/2/1 | 2/3/3 — no wrong edges; misses the Kvarn customer link every run, Lindqvist–Kvarn in 2 of 3 |
| kg-extract-2 | 2/3/3 | 2/3/3 — no wrong edges; Porto lab missing in 1 of 3 |
| kg-extract-3 | 1/2/1 | 2/3/3 — past-state trap avoided in all 3; members as works_at (acceptable); Fernleaf builders in 1 of 3 |
| kg-extract-4 | 2/2/3 | 2/3/3 — no wrong edges; misses Denmark and GridHarbor→Fjell every run |

Cost: 3,600–5,000 reasoning tokens, **31–40 s per answer** (thinking off: 3.5–4.7 s; Haiku 4–12 s;
Sonnet 5–7 s).

So thinking removes Qwen3.6's wrong and made-up edges and its format slips, which were the serious
errors; what remains is missed edges. It does not reach Haiku/Sonnet (3/3/3), and it costs ~8×
the time. For the knowledge pipeline this means: if wrong edges matter more than speed, thinking
on is a per-request change worth trying before any model switch. Qwen4 with thinking off scored
2/2/3 on kg-extract at 8–11 s, between these two; the second window below ran the trap texts on it.

## Second Qwen4 window (18:38–18:45, Omar's go): trap texts, thinking on, the real task

Same setup as the first window (engine 2.86.1 for the window, Q4_K_M, `-c 131072 --parallel 4`,
no MTP, warm job paused), then everything put back (2.83.0, qwen3.6 via `warm-model.sh`, warm job
bootstrapped, server on `*:1234`). Scored against `prompts/keys.md` with `scripts/list-relations.sh`.

| prompt | Qwen4 thinking off (3 runs, 9–12 s) | Qwen4 thinking on (1 run, 24–41 s) |
|---|---|---|
| kg-extract | 2/2/2 — Summit put in Stockholm in 2 of 3 (a must-not); competes edge missing in 1 | 3/3/3 |
| kg-extract-2 | 2/2/3 — denial trap avoided every run; Vela or Porto missing in 1 of 3 | 3/2/3 |
| kg-extract-3 | 2/2/3 — past-state trap avoided (no `uses` Pantry Link), but an undated `related_to` Pantry Link link every run | 3/3/3, same undated link |
| kg-extract-4 | 1/2/2 — never `competes_with` (Aurora–Voltwise only `related_to`); a reversed GridHarbor edge in 1 of 3; vendor trap avoided | 2/3/3 — no Denmark, GridHarbor only `related_to` |
| agent-read-first | 3/2 — reads the file first every run, but 2 of 3 as `run("cat -n …")` in a code fence instead of `read_file` | — |

Format point lost with thinking off: every answer came wrapped in a code fence.

Real task (`scripts/real-task.sh studio`, Qwen4 loaded under the router's model name
`qwen3.6-35b-a3b-mtp` for the run, because CCR routes every request to that name): **passed,
tests untouched, 12 turns, 65 s** — against Qwen3.6's 7 turns / 29–32 s and Haiku's 7–9 / 21 s.
The Studio log shows the requests streaming under that name while `lms ps` showed it backed by
`qwen4-35b-a3b`.

What it adds up to:
- Thinking off, Qwen4 is a small step up from Qwen3.6 thinking off (fewer made-up and reversed
  edges, traps mostly avoided) at ~2.5× the time per answer.
- Thinking on, Qwen4 is the best local result: 3/3/3 on three of four texts at 24–41 s, about the
  same time as Qwen3.6 thinking on (31–40 s), which still missed edges. Still short of Haiku and
  Sonnet (3/3/3 everywhere at 4–12 s).
- On the agent task Qwen4 is clearly worse than Qwen3.6: nearly twice the turns and twice the time.

## Decision
Recommended: stay on qwen3.6-35b-a3b-mtp (Omar decides). Qwen4 fixes most of the extraction
errors, but writes ~1.5× slower even with MTP and, on this one extraction prompt, still scores
below stock Haiku and Sonnet. It misses the checker's suggested bar (wall time within 15% of
today's) by a wide margin. Two prompts are a thin sample; the quality
gain is real but not enough on its own.

After the second window (18:45): the agent-session answer is firmer, stay on Qwen3.6 (Qwen4
took 12 turns / 65 s on the real task against 7 / ~30 s). For extraction batches, Qwen4 with
thinking on is the best local option measured (3/3/3 on three of four texts, ~25–40 s each); it
would run as a separate on-demand job with Qwen3.6 unloaded, since both do not fit beside the
embedder under the 72 GiB limit. Whether that beats sending extraction to Haiku is Omar's call.

**Update 20:08 (serving window, `records/2026-12-07-serving-setups.md`):** ggml-org's Dec 7 Qwen4
build with Qwen's updated MTP layer, on llama-server b13056, writes **147 tok/s** (96–99% of MTP
guesses accepted; 74 without), close to Qwen3.6's 155–175, and reads a 40K prompt faster (33 s
against 37 s). The speed objection above is mostly gone, but only on llama-server, and Claude Code
can't reach Qwen4 there directly (its chat template refuses Claude Code's effort field). Next: the
router path on llama-server, then re-score extraction and the bug fix on this build.

**Update 20:12 (through the router):** with llama-server holding port 1234 under the router's
model name, the Dec 7 build passed the bug fix twice through `claude-studio`'s router (8 turns /
46 s, 6 turns / 40 s; Qwen3.6: 7 / ~30 s) and scored 3/2/3, 3/2/3, 2/2/3, 2/2/3 on extraction with
thinking off at ~5–6 s per answer — better than the Dec 3 file and than Qwen3.6 thinking on.
Qwen4 is now a real candidate, but only on llama-server. Decision is Omar's;
see `automation-hub/docs/local-model-serving-design.md`.

Worth a second look when: an LM Studio engine built on llama.cpp after Dec 7 ships (Metal and
MTP fixes, and Qwen's updated MTP head, which needs a re-download); or for the extraction batch
only, where speed matters less than quality (run it as a separate, on-demand job, never next to
the kept 35B).

If switched later: add qwen4-35b-a3b to `automation-hub/scripts/lmstudio/models.conf` in place
of the 35B, plus the CCR default. Re-test when: LM Studio / engine upgrade, a Qwen4 27B or
smaller official release.
