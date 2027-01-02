---
name: lmstudio-tuning
description: Tune LM Studio on the Mac Studio (M3 Ultra, 96 GB) to balance speed and quality for local models — the lever table (engine, quant, context, flash attention, KV-cache quant, speculative decoding/MTP, parallel), a fixed-prompt A/B protocol with scripts that measure TTFT / prefill / decode tok/s, the leaderboards and places to web-search for "models of our time", and a decision-record format so results accumulate. Use when asking "is there a faster/better model or setting for the Studio", when a new model generation lands ("upgrade the Studio to Qwen4", "is the new Qwen out / can we run it"), to compare a local model with stock Claude ("how does it compare to Claude, which Claude model is it like"), before switching the CCR default model, or whenever a local session feels slow or low-quality.
---

# LM Studio tuning loop (mac-studio)

Goal: pick and configure local models with **measured numbers on our hardware**, not blog
claims. The loop is *inspect → research → hypothesize → A/B → decide → record → check for gaps* (section 7). For a whole
new model generation (e.g. Qwen3.x → Qwen4) and the comparison with stock Claude, follow section 6.

Past decisions live in `records/`. Launch path + CCR isolation: **claude-studio-launch**.
Model *discovery* for the knowledge pipeline: **knowledge-manager:model-select**.

## 0. Baseline facts (re-verify with step 1 — they drift)

| | |
|---|---|
| Studio | M3 Ultra, 96 GB unified; ssh `mac-studio`; API `http://192.168.1.131:1234` |
| Engines and kept models now | `studio-baseline.json`, written by `scripts/self-check.py --update`. Never copy a version into this file: it was wrong within a month. An engine change there means today's setup needs a re-measure before any comparison |
| `lms` | `/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms` |
| Kept models | `automation-hub/scripts/lmstudio/models.conf`: chat `qwen3.6-35b-a3b-mtp` (131072 ctx, parallel 4), embeddings `text-embedding-qwen3-embedding-8b` (8192). Their estimates must stay under the GPU cap (`gpu-wired-limit.sh`, 48 GiB) |
| RAM rule | wired memory ≤ 72 GiB, checked by the warm job before every load (`WARM_MAX_WIRED_GIB`); the kept models are ~36 GiB wired |
| Crash rule | The Studio has restarted itself 7 times when wired memory ran out; 6 came after an **MLX** model loaded next to the kept 35B. Only models in `automation-hub/scripts/lmstudio/models.conf` stay loaded, all GGUF; anything else pages Omar. Why: `automation-hub/docs/issues/2026-11-30-studio-watchdog-panics.md`. Always load test models by hand with `-c` (never let a bench call JIT-load one at its full context), and test an MLX build only with the kept 35B unloaded. |
| Interactive bar | > 30 tok/s decode feels live; 8–30 is batch-only; TTFT < 2 s warm for agent loops |

Apple Silicon is memory-bandwidth-bound: **MoE models** (35B-A3B, 30B-A3B) decode near
small-model speed at large-model quality, which is why they are our defaults.

## 1. Inspect (always first, read-only)

Run `scripts/self-check.py`: it compares the Studio with `studio-baseline.json` and lists stale facts,
missing files and overdue memory notes. The commands below are for looking closer.

```bash
LMS="'/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms'"
ssh mac-studio "$LMS ls --json" | python3 -c 'import json,sys; [print(m["modelKey"], m["format"], (m.get("quantization") or {}).get("name"), m.get("sizeBytes",0)//2**30,"GB") for m in json.load(sys.stdin)]'
ssh mac-studio "$LMS ps"                       # what is resident + context + parallel + TTL
ssh mac-studio "$LMS runtime ls"               # selected engine versions
curl -s http://192.168.1.131:1234/api/v0/models | python3 -c 'import json,sys; [print(m["id"], m.get("state")) for m in json.load(sys.stdin)["data"] if m["type"]=="llm"]'
ssh mac-studio "$LMS load <model> --estimate-only -c 65536"   # memory before committing
```

`lms ps` shows only *resident* models; LM Studio JIT-loads anything in `ls` on first request
(that first request pays the load time — see cold vs warm below). That on-demand load is at the
model's full context and sits beside the kept 35B: on 2026-11-30 it ran the Studio out of memory
and the watchdog restarted it (`automation-hub/docs/issues/2026-11-30-studio-watchdog-panics.md`).
So never send a request naming a model that is not kept unless the test below has made room.

## 2. Levers

| Lever | Where | What it does / our expectation (verify) |
|---|---|---|
| **Engine: GGUF (llama.cpp) vs MLX** | model format at `lms get --gguf|--mlx` | MLX decodes ≈1.4–1.8× faster (dense), up to ≈3× (MoE); llama.cpp prefills faster and is steadier past ~30K ctx. Agent loops are prefill-heavy (short answers, growing context) → GGUF often wins *effective* tok/s. |
| **Quantization** | `lms get model@q8_0` / `@q4_k_m` / MLX `4bit`/`8bit` | Q4_K_M is the speed default; Q8/8bit costs ~2× RAM for accuracy on structured extraction. Test on `kg-extract.md`. |
| **Context length** | `lms load -c N` | KV cache grows with N; keep ≤ ~140K; only allocate what the session needs. |
| **Flash Attention** | GUI per-model default (no CLI flag found) | Set explicitly **On** (not Auto) for GGUF; speeds prefill, required for KV quant. |
| **KV-cache quant** | GUI per-model default | **Q8_0** on GGUF: less RAM, faster prefill, negligible quality loss. MLX KV quant had model compat issues — test. |
| **Prefill / eval batch** | GUI | 512 → 2048–8192 reported ≈1.5× prefill on MLX. |
| **Speculative decoding: MTP** | `lms load --speculative-draft-mtp` | Qwen3.5/3.6/Gemma-4 ship MTP heads. Reported ≈1.4–2.6× via MLX. On llama.cpp-Metal it did nothing in Sept 2026 but pays now (Dec 2026: Qwen3.6 97 → 172 tok/s on llama-server, LM Studio turns it on for this model). Only pays with acceptance ≥ ~60–70% and low-entropy output (code, JSON). |
| **Speculative decoding: draft model** | `--speculative-draft-simple --speculative-draft-model <0.5–1B same family>` + `--speculative-draft-max-tokens 2–8` | Same caveats; draft must fit in RAM alongside target. |
| **Parallel** | `lms load --parallel N` | Continuous batching (0.4.0+). Raises total throughput for fan-out sub-agents, lowers per-stream speed. Sweep 1/2/4/8. |
| **TTL / keep loaded** | `--ttl s` | Set long TTL on the CCR default so the first turn of a session isn't a cold load. |
| **Per-request** | API | `temperature 0` for tools/JSON; `max_tokens`; `response_format` JSON schema. |

## 3. A/B protocol (the only part that produces trustworthy numbers)

Rules: same prompt file, same `max_tokens`, `temperature 0`, N ≥ 3 runs, **compare warm
runs** (the first request to a non-resident model includes JIT load; the script flags it),
change **one lever at a time**, keep the Studio otherwise idle (no other model resident
unless that is the variable). To bench a model that is not on the kept list, unload the kept
35B first (`lms unload qwen3.6-35b-a3b-mtp`), load the candidate with an explicit `-c`, and let
`warm-model.sh` restore the kept set afterwards (it runs every 15 min, or run it by hand).

```bash
S=~/.claude/skills/lmstudio-tuning/scripts
$S/bench.sh qwen3.6-35b-a3b-mtp 3                          # TTFT / prefill / decode, JSON per run + SUMMARY
$S/bench.sh qwen3.6-35b-a3b-mtp 3 ../prompts/kg-extract.md 512
$S/ab.sh "qwen3.6-35b-a3b-mtp|-c 131072" "qwen3.6-35b-a3b-mtp|-c 32768" 3   # loads each config, benches, logs
```

Both append `SUMMARY` lines to `records/bench-log.jsonl`. Effective throughput for an agent
turn = `completion_tokens / wall_s`, which is what the user feels; decode tok/s alone
flatters MLX. Quality is scored by hand on the fixed prompts (see `prompts/README.md`):
correctness, format compliance, no hallucination, valid tool call, 0–3 each.

Tools worth reaching for beyond the scripts: `llama-bench` (raw prefill/decode isolation,
GGUF only), `promptfoo` (prompt-set regression across models), `lm-evaluation-harness`
(standard tasks), `aider --model` on a small repo for a real agentic edit loop.

## 4. Research: where to look for "models of our time"

Check monthly, or before any switch. Prefer contamination-resistant, verifiable boards.

| Question | Source |
|---|---|
| Agentic coding | SWE-bench Verified https://www.swebench.com ; Aider Polyglot https://aider.chat/docs/leaderboards/ |
| Tool / function calling | BFCL https://gorilla.cs.berkeley.edu/leaderboard.html |
| General, fresh questions | LiveBench https://livebench.ai ; LiveCodeBench https://livecodebench.github.io |
| Open-weight cross-view | https://www.vellum.ai/open-llm-leaderboard ; HF Open LLM Leaderboard |
| Speed / price / context | https://artificialanalysis.ai |
| Human preference | https://lmarena.ai |
| Apple-Silicon reality | r/LocalLLaMA ; famstack.dev MLX-vs-GGUF series ; yage.ai MLX benchmarks |
| What LM Studio can run now | https://lmstudio.ai/models (staff picks; `lms get` names) ; https://lmstudio.ai/blog (engine features) |
| Embeddings | MTEB https://huggingface.co/spaces/mteb/leaderboard |

Web-search templates: `"<model>" MLX M3 Ultra tok/s`, `"<model>" LM Studio MTP speculative`,
`site:reddit.com/r/LocalLLaMA "<model>" apple silicon`, `"<model>" BFCL OR "Aider polyglot"`.
Fit filter: params × bits/8 × ~1.15 ≤ 72 GB; MoE preferred; 256K-class context; MTP head
is a plus; must exist as GGUF *or* MLX in the LM Studio catalog.

## 5. Decide and record

Write `records/YYYY-MM-DD-<topic>.md` using `records/TEMPLATE.md`: hypothesis, configs, the
`bench-log.jsonl` lines, quality scores, decision, and what to re-test when. Then apply the
decision where it lives:
- CCR default model / tiers → `claude-studio-launch` skill (SQLite provider + `~/.claude-studio/settings.json`).
- Knowledge pipeline models → `knowledge-manager:model-select`.
- Which models stay loaded, and their context, parallel and TTL → one line each in
  `automation-hub/scripts/lmstudio/models.conf`, read by `warm-model.sh` (the
  `com.automationhub.lmstudio-warm` LaunchAgent, every 15 min and at login), which loads each
  listed model and pages about any loaded model that is not listed. Check a new line fits first:
  `lms load <model> --estimate-only -c <context> --parallel <parallel>`.

### 5a. Ship a changed setup to `claude-local`

`claude-local` (a shell command; the script is `claude-studio-launch/scripts/claude-local.sh`)
launches Claude Code on one of the setups in `claude-studio-launch/setups/`. Plain `claude-local`
runs the one `claude-studio-launch/current-setup.json` names; `claude-local-<setup>` runs a named
one, swapping the Studio over. So:

- **A decision switches the everyday setup:** in the same PR as the record, change
  `current-setup.json`'s `setup`, `decided`, `record` and `blog_post` (step 5b), and the keep-loaded
  job if the new setup runs on LM Studio.
- **A setup worth launching by name** (a candidate, or a second model kept around): add
  `setups/<name>.json`, its router provider (claude-studio-launch, "CCR config internals"), and a
  `claude-local-<name>` function in the workspace's `functions-tools/claude-local.sh`. A server
  other than `lmstudio` or `omlx` needs its check and swap added to `claude-local.sh`.
- **Then check:** `claude-local[-<name>] --check`, and one real session each way, since a swap
  changes the Studio: `claude-local-<name> -p "Reply with exactly: local ok"`.

A decision that keeps today's setup changes nothing here; it still gets a record.

### 5b. Write the round up as a blog post

Every round of experiments that ends in a decision (switch or stay) gets a post on the blog
(`omars-lab.github.io`, `bytesofpurpose-blog/docs/craft/generative-ai/my-genai-workflow/`), so
the numbers reach readers and the next round starts from them. Model the post on
`setting-up-a-local-model-rig.md`: the journey, the experiments, the numbers, the configuration
arrived at, how to repeat it, key takeaways for readers' own rigs, and the appendices (the
questions with their strategies, the wiring, the configurations, the test texts). Write the
journey with the blog repo's `write-post-journey` skill.

- **One post per round**, linked from the last one ("what changed since"), not an endless edit
  of the first. A small follow-up (one more measurement) may update the existing post instead.
- **Draft only:** `draft: true`, in a worktree on a `draft/<slug>` branch, opened as a draft PR.
  Run the blog's checks (`make validate-structure`, `node scripts/validate-mermaid-render.mjs
  <file>`) and open it through the hub's blog preview with page comments for Omar's review.
- **Dogfood the setup steps:** before the post goes live, run its install and launch commands
  word for word (the blog repo's "Dogfood what we publish" rule).
- **Never quote the long-context prompt** (`make-long-context.sh` output): it is built from
  Omar's own documents. The trap texts and tasks in `prompts/` are made up and fine to quote.
  No LAN addresses or private repo names in the post.
- **The social tip** is the engagement hub's job: message the `plan-genuine-engagement-hub`
  session with the post's slug and its headline numbers; it drafts the LinkedIn tip.
- Nothing publishes, merges or posts without Omar.
- Put the post's slug in `current-setup.json`'s `blog_post` when the round changed the setup.

Finding what to test next is the `local-model-discovery` skill; this skill tests it.

## 6. Upgrading to a new model generation (and how it stacks up against Claude)

Use when a new family lands (Qwen4, the next Gemma, ...). The cheap checks that can rule the
model out come first.

1. **Find the real builds, not look-alikes.** Only the vendor's own Hugging Face org,
   `lmstudio-community` (LM Studio's own team) and `ggml-org` (llama.cpp's own team) count; random "Qwen4-27B" repos are often fakes.
   `scripts/find-builds.sh <name>` lists both orgs' repos with the size of every file.
2. **Size the fit from the real file sizes**, not params × bits: new architectures carry extra
   tables (Qwen4-35B-A3B has a ~20B n-gram embedding table, so its Q4_K_M is 36 GB, not ~20).
   Budget = file + KV cache at the context you load + whatever else stays resident (the
   embedding model, ~5 GB) ≤ ~72 GB. Confirm with `lms load <key> --estimate-only -c 131072`.
3. **Can the engine run it?** `lms runtime ls` for engine versions; download the smallest
   official build (`lms get <hf-url>@q4_k_m --gguf -y`), try `--estimate-only`, then a real
   load. "Unknown architecture" means a newer engine is needed (`lms runtime update`). If LM
   Studio has none yet, **don't wait: run llama.cpp's own server** for the test window. Its
   official Mac build is published within hours of each fix
   (`gh api repos/ggml-org/llama.cpp/releases`, asset `llama-<tag>-bin-macos-arm64.tar.gz`),
   unpacked on the Studio under `~/opt/llama.cpp/<tag>/` (no Homebrew there), and pointed at the
   GGUF already in `~/.lmstudio/models`:
   `llama-server -m <file.gguf> --alias <name> -c 131072 -np 4 --kv-unified -ngl 999 -fa on
   --reasoning off [--spec-type draft-mtp] --host 0.0.0.0 --port 8089`
   (this matches LM Studio's own `-c 131072 --parallel 4` load). Unload the LM Studio copy first
   and stop the server (`pkill -f "llama-server.*--port 8089"`, check it is gone) before the
   kept model reloads. Measure it with `compare-setup.sh`; design and results in
   `automation-hub/docs/local-model-serving-design.md`.
   **When the vendor updates the MTP layer** (Qwen4, Dec 7), the GGUF repos re-convert at
   different speeds: check each repo's commits (`https://huggingface.co/api/models/<repo>/commits/main`)
   and the file hash, not the file name. ggml-org ships MTP as a separate file
   (`mtp-<model>-Q8_0.gguf`), loaded with `-md <file> --spec-type draft-mtp`; the draft acceptance
   in the server log says if it is the good one (Qwen4: 0.69 old → 0.96–0.99 updated, 74 → 147 tok/s).
4. **Re-bench the current model the same day** (engines drift between months), then the new
   one, one lever at a time with `ab.sh`: GGUF vs MLX → quant (Q4 / Q6 / MLX 4/6-bit) → MTP
   (re-test per model and engine; it now pays on llama.cpp too) → context and parallel. Check that
   `reasoning_effort: none` still turns thinking off on the new model.
   **The ordinary way is one file and one command** (since January 2027): fetch the files with
   `prepare-candidate.sh` (nothing running is touched), list the setups in `windows/<date>.json`, check
   with `test-window.py <file> --plan`, get Omar's go for a time, then run it. It takes LM Studio offline and
   pauses the keep-loaded job and the pull request tests, and puts them back at the end, also after an error.
   Measure each candidate with its own card's sampling, and with the thinking level it will really be used at.
   By hand, for what the script doesn't cover:
   **A test window is a swap**, because a ~36 GB candidate plus the kept models passes the 72 GiB
   wired limit: agree a time with Omar (it interrupts `claude-studio` sessions and the warm job
   pages about the unlisted model), `lms unload qwen3.6-35b-a3b-mtp`, `lms load <candidate>
   -c 131072 --parallel 4 --identifier <candidate>`, bench, `lms unload <candidate>`, then run
   `scripts/lmstudio/warm-model.sh` on the Studio to put the kept model back. Pause the warm job
   for the window (`launchctl bootout gui/$(id -u)/com.automationhub.lmstudio-warm`, then
   `bootstrap` it again after), or it pages about the candidate and may reload the old model next
   to it. If the candidate needs a newer engine, `lms runtime select` it for the window and
   select the old one again **before** the kept model reloads.
   **Gates before any speed lever** (from the Qwen4 research, 2026-12-07): wired memory stays
   under the estimate with no whole-file `mlock` in the load log; thinking turns off with
   `reasoning_effort` `none` *or* the model's own word (Qwen4: `off`); tool calls come back as
   structured `tool_calls`, not text (LM Studio #2723); `--parallel 4` survives four requests at once.
   A failed gate ends the window; record it and wait for the next engine.
5. **Claude reference ("out of the box").** Run the same prompt files through stock Claude with
   `scripts/claude-ref.sh <haiku|sonnet|opus|fable> 3 <prompt>`: Claude Code in safe mode, no
   CLAUDE.md, skills, plugins or tools, so it is Claude as shipped, on the subscription login.
   Score both answers on the same 0–3 rubric. Compare **quality** and **wall seconds per
   answer**; tok/s over a network API is not comparable to local decode. Then run the three real tasks (one bug fix tells you little about agent speed; run each two or three times)
   both ways with `scripts/real-task.sh claude sonnet` and `scripts/real-task.sh studio <key>`, with `REALTASK=invoice|csvreport|schedule`
   (needs the CCR gateway up), and record turns, wall time and whether it finished.
   Those three measure speed only, since every setup passes them. **To compare intelligence use the
   three harder ones,** `REALTASK=hard-gitignore|hard-cron|hard-stock`: written rules, a few visible tests, and
   hidden checks the model never sees, so a run scores "checks passed of checks". One run screens, three
   decide; with this few tasks only a large gap is real, and the independent boards (section 4) carry more weight. CCR sends
   every request to its one configured model name whatever `--model` says, so to run a candidate
   through it, load the candidate under that name for the run
   (`lms load <candidate> --identifier qwen3.6-35b-a3b-mtp`; `lms ps` shows which file backs it)
   instead of editing the router's config, and unload it before the kept model comes back.
   For a candidate on llama-server, the same trick: `lms unload --all; lms server stop`, start
   llama-server on `--port 1234 --alias qwen3.6-35b-a3b-mtp`, and afterwards
   `lms server start --port 1234 --bind 0.0.0.0` before running `warm-model.sh` (the embedder is
   down for the window). For an MLX candidate, oMLX does the same job: install from source
   from the release's prebuilt package, which carries the native kernels (`uv venv -p 3.12`, then
   `uv pip install omlx-<tag>-cp312-cp312-macosx_15_0_universal2.whl` from
   github.com/jundot/omlx/releases; a source `pip install -e .` skips the kernels and halves
   prompt-reading speed). Check: `python -c "from omlx.custom_kernels import native_kernel_status; print(native_kernel_status())"`
   (all five `available: True`). Per-model settings (KV cache format `turboquant_kv_*`,
   `mtp_enabled`) live in `~/.omlx/model_settings.json`, read at start;
   put the model folder in a directory under the router's name (a symlink), and run
   `omlx serve --model-dir <dir> --host 0.0.0.0 --port 1234 --api-key <the router's key> --memory-guard-gb 60 --headless`.
   It refuses network clients without a key; `bench.sh`/`compare-setup.sh`/`real-task.sh` send
   `BENCH_API_KEY`. **The server runs as `omlx-server`, not `omlx serve`:** stop it by that name
   (`pkill -f omlx-server`) and check port 1234 is free (`lsof -iTCP:1234 -sTCP:LISTEN`)
   before `lms server start`, or LM Studio fails to bind and the warm job loads its models next
   to the still-running MLX copy (Dec 7: 80 GiB wired, swap). Which Claude tier to compare against: the one the
   vendor's own announcement and the independent boards (section 4) put it next to; write down
   which boards said so, with dates.
6. **Switch only with the record in hand** (section 5). The switch is the model's row in
   `automation-hub/scripts/lmstudio/models.conf` (GGUF only) plus the CCR default; keep the old model on disk until a week of real
   sessions has passed.

## 7. Close the round: gaps, stale facts, memory

Every round ends here, also one that changes nothing.

1. **Put the numbers on the page.** Score extraction runs with `score-extraction.py --log`, then run
   `make bench-collect` in automation-hub and look at the page (http://benchmarks.localhost). A label it
   reports as unplaced gets a line in `benchmarks/setups.json`. Its last section lists what the
   numbers don't cover: that is the next round's work.
2. **Save the new baseline:** `scripts/self-check.py --update`, only after today's setup was
   re-measured on those engines.
3. **Run `scripts/self-check.py` again** and fix each line it prints, in the skill, the setup files or
   the memory folder.
4. **Ask what the script can't.** Do the tests still separate the models? When every setup passes a
   task, it measures speed only: add a harder one. Did a gotcha below stop being true on the new
   engine? Re-test or date it. Did a step in this file fail or need a workaround? Correct the step.
   Has Claude moved on? Re-run `claude-ref.sh` when `model_used` shows an older version than the alias
   gives today.
5. **Memory:** update the note this round overtakes, delete what is wrong, and give every open question
   a `review_by: YYYY-MM-DD`. A trial needs its end date and the evidence that will settle it written
   down when it starts.

## Scripts — when to use each

| Script | What it does | When | Command |
|---|---|---|---|
| `bench.sh` | TTFT / prefill / decode for one model on LM Studio, N runs | any speed number | `scripts/bench.sh <key> 3 [prompt] [max_tokens]` |
| `ab.sh` | loads each config in turn, benches it, logs | one lever at a time | `scripts/ab.sh "<key>" "<key>\|<lms load flags>" 3` |
| `find-builds.sh` | vendor + lmstudio-community repos with file sizes | before any download of a new model | `scripts/find-builds.sh Qwen4 [Qwen]` |
| `make-long-context.sh` | builds a ~30K-token prompt from local docs with a planted fact | long-context speed and recall | `scripts/make-long-context.sh /tmp/long.md 120000 <docs...>` |
| `real-task.sh` | one real coding task in a fresh copy of `prompts/realtask-<task>/` (`REALTASK=invoice` one-file bug, the default; `csvreport` bugs across two files; `schedule` a missing function; `hard-gitignore`, `hard-cron`, `hard-stock` scored by hidden checks), on stock Claude, the local model via CCR, or Claude Code straight at a server's `/v1/messages`; reports passed, tests untouched, turns, wall s (a failed run is recorded, not dropped) | the real-task step in section 6; checking a server works with Claude Code; `--test` proves the hidden checks against a reference solution | `scripts/real-task.sh claude sonnet` / `scripts/real-task.sh studio <key>` / `BENCH_EFFORT=low scripts/real-task.sh direct <model> http://192.168.1.131:8089` |
| `compare-setup.sh` | one setup (server + model) measured the same way: writing speed, a ~40K-token prompt read fresh and again with a new question, four requests at once | comparing servers (LM Studio vs llama-server vs ...) or engines | `scripts/compare-setup.sh <base-url> <model> <label> <long-prompt.md>` |
| `prepare-candidate.sh` | downloads a model to the Studio with a disk check and a size check of every file, or installs an oMLX version beside the old ones; nothing running is touched | before a window | `scripts/prepare-candidate.sh model <org/repo> [--dry-run]` / `scripts/prepare-candidate.sh omlx 0.8.9` |
| `test-window.py` | a whole A/B round from `windows/<date>.json`: pause, serve each setup alone, check it answers and calls tools, speed, quality, harder tasks, put everything back | the test window, **with Omar's go** | `scripts/test-window.py windows/<date>.json --plan`, then without `--plan` (`[--only ID] [--runs 3]`); `--test` |
| `run-dir.sh` | makes one folder per run for saved answers, outside git: iCloud `CloudDesktop/data/tuning/<UTC time>-<label>/` (or `TUNING_DATA`); summaries in `bench-log.jsonl` name it as `out_dir` | the other scripts call it; source it to save answers from `bench.sh` | `BENCH_OUT="$(. scripts/run-dir.sh; tuning_run_dir <label>)" scripts/bench.sh …` |
| `self-check.py` | what has gone stale: Studio versions against `studio-baseline.json`, files the three skills name, memory notes (dead links, past `review_by`, open with no date), age of the shortlist and the decision | first and last in every round (sections 1 and 7) | `scripts/self-check.py [--update] [--no-studio]`; `--test` |
| `score-extraction.py` | scores saved kg-extract answers against `prompts/keys-rules.json` (the machine form of `keys.md`): facts found, made-up facts, bare JSON, ids; `--by-label` gives means per run; `--log` adds them to `bench-log.jsonl`, which the benchmark page reads | comparing quality across setups or models without scoring by eye; `--test` checks the scorer | `scripts/score-extraction.py "$TUNING_DATA"/*/*.json --by-label` |
| `list-relations.sh` | prints each extraction answer's edges by name, flags code fences and names-not-ids | scoring extraction runs against `prompts/keys.md` | `scripts/list-relations.sh "$TUNING_DATA"/<run folder>/*-kg-extract-3-r*.json` |
| `claude-ref.sh` | same prompt through stock Claude, answers saved for scoring | the Claude comparison in section 6 | `scripts/claude-ref.sh sonnet 3 prompts/agent-turn.md` |

## Gotchas collected so far

- **The user's own Claude Code settings leak into "stock Claude" (Jan 2027):** `--safe-mode` keeps the advisor model,
  the effort and pinned model names, so Fable helped Haiku on a task and `opus` meant 5.5. `real-task.sh` and
  `claude-ref.sh` now skip user settings. Read `model_used` in the log: more than one model means no fair reference.
- **Thinking off costs a lot on agent work (boards, Jan 2027):** Qwen4 scored 0.5% on
  Terminal-Bench 4.1 with thinking off, 11.6% at low, 21.7% at its highest level. Our router turns it off. Our own
  first run agrees in part: low took one task of three from 78 to 96 of 96 checks, at over twice the time.
- **Qwen 3.6 on LM Studio engine 2.90.0 writes 98 tok/s (Jan 2027)** against about 158 on 2.83.0. Cause not proven.

- **oMLX (0.8.5, Dec 2026):** with its native kernels (prebuilt package) Qwen4 reads prompts at
  ~2,100 tok/s, twice LM Studio and llama-server; without them (source install) ~1,100. Its
  8-bit KV cache and MTP made no measurable difference. Claude Code connected directly gets
  Qwen4 with thinking **on** (oMLX honours the effort field); go through the router to turn it
  off. It saves CLI flags to
  `~/.omlx/settings.json` (port, host) and keeps an SSD cache in `~/.omlx/cache` (13 GB after
  one window). Stop it as `omlx-server` (section 6, step 5).

- **Qwen4 (2026-12-07, engine 2.86.1):** `reasoning_effort: "none"` turns thinking off; the
  model's own word `"off"` gets HTTP 400 from LM Studio. MTP *does* pay here (+36% decode),
  unlike Qwen3.6 on the older engine, so re-test MTP per model and engine, not once.

- `lms runtime get <engine>@<ver> -y` **selects** the new engine as it installs, even though it
  prints "Select the runtime using: …" (seen 2026-12-07, 2.83.0 → 2.86.1). The kept models then
  reload on it after any restart. Run `lms runtime select <engine>@<old>` straight after unless
  you mean to switch; `lms runtime update --all --dry-run` shows what is on offer safely.
- A new architecture can be listed and estimated (`lms ls` shows it, `--estimate-only` gives a
  number) by an engine that cannot run it. Only a real load proves support; check the engine's
  llama.cpp build number against the release that added the architecture first.

- **Thinking is the biggest lever for agent turns.** Qwen3.5 reasoning models burn 300–1000+
  `reasoning_tokens` before a 5-token answer. `"reasoning_effort": "none"` in the request body
  disables it (measured: 375 → 6 completion tokens); `chat_template_kwargs.enable_thinking`
  and `/no_think` do **not** work through LM Studio's API. Bench with
  `BENCH_EXTRA='{"reasoning_effort":"none"}'`. For CCR sessions the router adds it via the
  `lmstudio` provider's `extraBody` (done 2026-09-01; recipe + proof in `claude-studio-launch`).
- `--speculative-draft-mtp` only works "when supported by the model": an MLX 4bit conversion
  without the MTP head silently loads without it (no draft lines in the server log,
  identical tok/s). Check the model card for MTP weights before testing. And even **with** the head
  (Qwen3.6-35B-A3B GGUF: `draft acceptance = 0.86–0.94` in the server log) llama.cpp Metal gave
  **no decode gain** (105 vs 106 tok/s; `--parallel 1` no help) — in Sept 2026. By Dec 2026 it
  pays: LM Studio loads Qwen3.6 with the MTP draft on (159 tok/s), llama-server b13056 gives 97
  without and 172 with `--spec-type draft-mtp`. Re-test it, don't assume.
- **Claude Code straight to a local server** (`ANTHROPIC_BASE_URL`, no router; both LM Studio
  0.4 and llama-server speak Claude's `/v1/messages`): Claude Code always sends
  `output_config.effort` ("medium" by default, no "off" level). LM Studio turns that into thinking
  **on** (12 turns / 46 s on the bug fix against 7 / ~30 s through the router), so `claude-studio`
  keeps the router. llama-server started with `--reasoning off` overrides it and runs Qwen3.6
  with thinking off, no router needed. Qwen4's chat template on llama-server refuses the request
  outright: "medium" gets a 400 (levels: low, high, xhigh) and `--effort low` clashes with
  `--reasoning off`; Qwen4 needs the router there.
- Non-catalog HF GGUFs: `lms get user/repo@quant` fails ("artifact does not exist"); `curl -L -C -`
  the file, then `lms import <file> --user-repo user/repo -y` (a hand-placed file under
  `~/.lmstudio/models/` is not indexed). First import prompts "Do you wish to continue?" which
  `-y` does not answer: `printf 'Y\n' | ssh -tt mac-studio 'lms import …'`. Key becomes lowercase repo name.
- `lms load` defaults to the model's **full** context (256K for Qwen3.5 → ~58 GB estimated
  peak for the 27B) and `--parallel 4`. Always pass `-c` for the session size you need.
- Same-prompt repeats hit the prompt cache: warm "prefill" of 5000+ tok/s is cache reuse.
  Use `BENCH_NOCACHE=1` to measure real prefill (35B-A3B GGUF ≈ 1000 tok/s; MLX ≈ 800).
- Server log: `~/.lmstudio/server-logs/YYYY-MM/YYYY-MM-DD.N.log` on the Studio (has
  `context_fit` lines with estimated peak RAM per load; no speculative acceptance stats).

- Reasoning output arrives in `reasoning_content`; usage reports `reasoning_tokens` separately — budget `max_tokens` for both when thinking is on.
- Speculative decoding hard-froze at 120K+ context in the field; keep ≤ 140K with it on.
- Prompt caching in LM Studio's MLX runtime was reported broken for Qwen3.5 (huge effective
  slowdown on multi-turn); MLX engine ≥ 1.8.5 adds KV checkpointing — re-test after upgrades.
- `lms server` binds `127.0.0.1` unless started with `--bind 0.0.0.0` (ours is LAN-bound).
- "Cannot truncate prompt" (`n_keep`/`n_ctx`) = context too small for the system prompt; raise `-c`.
