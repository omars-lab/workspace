---
name: local-model-discovery
description: Find new open models (and new engine releases) worth testing as the Mac Studio's local Claude Code model, and say for each whether it fits in memory, at how many bits, how fast it should run, whether a ready GGUF or MLX build exists, and whether we tested its family before. Produces a ranked shortlist that the lmstudio-tuning skill then tests. Use for "what new local models are out", "is there anything better to run locally", "find models worth testing", "what should we try next on the Studio", a monthly check, or when a new model family or a llama.cpp / oMLX release lands. Not for testing a model (lmstudio-tuning) or picking the knowledge pipeline's embedding and summary models (knowledge-manager:model-select).
---

# Local model discovery

The tuning loop (`lmstudio-tuning`) tests and decides. This skill feeds it: what is new, what
fits the Studio, what is worth a test window, and why. It never runs a test window itself; those
take the local model offline and need Omar's go.

The Studio: M3 Ultra, 96 GB shared memory, 72 GB ceiling for loaded models. The model file budget
is about 60 GB once the embedding model (~5 GB) and the conversation memory (KV cache) are counted.
Today's setup and the bar to beat: `claude-studio-launch/current-setup.json` and the latest record
in `lmstudio-tuning/records/`.

## Scripts — when to use each

| Script | What it does | When to use | Command |
|---|---|---|---|
| `scripts/discover.py` | Recent text models from the vendors' own Hugging Face orgs, plus whatever is trending there from labs we don't list: size, largest bit size that fits, speed class (mixture of experts with few active parameters is fast), tested before or not, ready builds from lmstudio-community, ggml-org, mlx-community and unsloth. Also the installed engines against their latest releases. Ranked Markdown, then **every recent model it left out and why**, and the gaps in its own search | Step 1, every run | `scripts/discover.py [--days 60] [--top 15] [--budget-gb 60] [--min-b 14] [--vendors Qwen google …] [--trending 200]`; `--test` for self-tests |
| `../lmstudio-tuning/scripts/self-check.py` | Finds stale facts: engine versions, missing files, overdue memory notes, an old shortlist | Steps 1 and 7 | `self-check.py [--no-studio] [--update]` |
| `../lmstudio-tuning/scripts/find-builds.sh` | Every file and its size in a model's trusted repos | Step 3, to size the fit from real files | `find-builds.sh <name> [vendor-org]` |

## Steps

1. **List.** Run `../lmstudio-tuning/scripts/self-check.py` first, so you don't compare against a stale
   baseline. Then run `scripts/discover.py`. It prints candidates (fits, not tested, fast, newest),
   the engine table, the gaps in its own search, and what it left out. **Read the last two**: a model
   you have heard of that sits under "left out" for a wrong reason is a bug in the script. Raise
   `--days` after a quiet month. When Omar names a model, search for it by name too
   (`https://huggingface.co/api/models?search=<name>`) and say plainly if it is API only.
2. **Check what others measured.** For each candidate that fits, search the sources in
   `lmstudio-tuning` section 4 (coding and tool-use leaderboards, Apple-silicon reports, r/LocalLLaMA)
   with its templates. Note: agentic coding and tool-calling scores against today's model, any
   tok/s reported on an M-series Ultra, and known problems (chat template, tool calls, no MLX
   support yet). Record whether each page was fetched or only seen as a search snippet.
3. **Size it from the real files.** `find-builds.sh <name>` for the candidates you keep. New
   architectures carry extra tables, so trust file sizes over the script's estimate.
4. **Judge each one** against today's setup on three questions, the same ones the blog post asks:
   could it find more facts than today's model, could it run as fast for Claude Code, and can
   our servers run it (LM Studio's engines, llama-server, oMLX). A model that is only bigger, not
   better on coding or tool use, is not worth a window.
5. **Write the shortlist** to `shortlists/YYYY-MM-DD.md` (template below), at most five models,
   ranked, each with why it is worth testing, what file and server to test it on, what it is
   compared against, and its risks. Engine releases that touch our servers go in the same file:
   a new llama.cpp or oMLX release is worth a speed re-test of today's setup.
6. **Hand over and publish.** Refresh the benchmark page, which shows this shortlist beside the measured
   setups: `make bench-collect` in automation-hub (page: http://benchmarks.localhost, from the launcher). The top pick goes to `lmstudio-tuning` section 6 (download, fit check, test
   window). Ask Omar for the window; never take the local model offline without his go.

7. **Leave the skill better than you found it.** Run `../lmstudio-tuning/scripts/self-check.py`, then
   ask the three questions below. Fix what you can in the same branch; the rest is one backlog line
   each. A run that changes nothing says so in the shortlist.
   - **What did we miss, and why?** Take the models people were talking about that the script did not
     list, and trace each one to its cause: an org not in `VENDORS`, a name `SKIP` dropped, a card
     with no size. Fix the cause and add a self-test for it. (In January 2027 this found Meta's Muse
     under a new org, `meta-models`, and Mistral's 95B with no size on its card.)
   - **What did we believe that is no longer true?** Versions, prices, "no build yet", "too slow
     on this engine". Correct the text and its date.
   - **Which memory notes did this run overtake?** Update the note, or delete it when it is wrong. A
     note about an open question carries `review_by: YYYY-MM-DD` under `metadata`; when the date
     passes, find out what really happened (logs, shell history) and write that down. Silence is
     not a decision.

## Shortlist template

```markdown
# Local model shortlist, YYYY-MM-DD

Today's setup: <model> on <server> (current-setup.json). Bar: <facts found of 34>, <s per answer>, <tasks>.

| Rank | Model | File to test | Server | Why test it | Compared with | Risks |
|---|---|---|---|---|---|---|

## Engines
| Engine | On the Studio | Latest | Worth a re-test? |

## Sources
- <url> (fetched | snippet): <what it says>
```

## Don't

- Don't download or load anything here; sizing comes from file lists. Downloads happen in the
  tuning loop's window.
- Don't test a fine-tune before its base: the script lists it under "built on" from the card's `base_model`.
- Don't trust a model card's own benchmark table alone; look for a leaderboard or a second report.
- Don't keep a family off the list only because we tested it; a new size, file format or engine
  can change the result (6-bit Qwen4 did).
