Fixed prompt set for A/B runs. Keep these files stable; add new ones rather than editing,
so historical records in `records/bench-log.jsonl` stay comparable.

- `agent-turn.md` — ~450 tokens, tool-calling next-step; the shape of a Claude Code turn.
- `kg-extract.md` — ~250 tokens, structured KG extraction; the knowledge-graph workload.
- `kg-extract-2/3/4.md` — more extraction texts with traps: a denial ("did not join"), a past state ("left in 2024"), a vendor that is not a partner.
- `agent-read-first.md` — a bug fix where the right next step is to read the file, not write it.
- `keys.md` — what each answer must and must not contain; score against it.
- long context — built, not stored: `scripts/make-long-context.sh <out> 120000 <docs...>` plants a fact near the start and asks for it at the end (key: drawer 7, Wednesday). The source docs are the user's own, so the built file is not committed.

Quality scoring (manual, 0–3 each): correctness, format compliance, hallucination-free,
tool-call validity. Record scores in the decision record, not the jsonl.
