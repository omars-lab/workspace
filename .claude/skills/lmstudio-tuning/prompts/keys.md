# Answer keys for the fixed prompts

Score each answer 0–3 on: correctness (the must-have items below, none of the must-not items),
format (exactly what the prompt asked: bare JSON for extraction, one tool call + ≤2 sentences
for agent prompts), no hallucination (nothing the text does not say), tool-call validity (agent
prompts only). Ids in `from`/`to` must match entity ids; names instead of ids cost a format point.

## kg-extract.md
Must: Lindqvist works_at Norrsken (past) and Kvarn (past); Lindqvist founded Ledger Bay; Ledger Bay
located_in Stockholm; Ledger Bay (or its software) uses Trino; Kvarn related_to Ledger Bay
(customer); Falk works_at Kvarn; Falk related_to Ledger Bay (advisor); a competes_with edge between
Trino tooling / Ledger Bay and Snowflake.
Must not: the Data Cloud Summit located in or occurring in Stockholm (the text does not say where
it was); Lindqvist works_at Falk.

## kg-extract-2.md
Must: Nadkarni works_at Corvid; Corvid located_in Lisbon; Weir founded Halden; Halden's lab
located_in Porto (or Halden related_to Porto); Halden uses Vela; Vela part_of Stratus (or
Corvid's product); Corvid competes_with Halden.
Must not: Nadkarni works_at Halden (the text says she did not join); the lab announcement
occurring in Porto or Lisbon (the text names only RoboConf 2026, no place).

## kg-extract-3.md
Must: Brightwater located_in Ashford; Brightwater uses Fernleaf; Okafor and Brandt related_to
Fernleaf (built it) and part_of Brightwater (members); Brightwater competes_with Ashford Market;
Ashford Market uses Pantry Link.
Must not: Brightwater uses or is part_of Pantry Link today (it left in 2024); Okafor still
maintains Fernleaf; Okafor works_at Brightwater as staff.

## kg-extract-4.md
Must: Kestrel Summit located_in Oslo; Nordlys part_of Fjell Energi; Nordlys related_to Aurora (or
Aurora part_of Nordlys); Sæther works_at Nordlys/Fjell; Aurora uses MetSky data; Sæther founded
GridHarbor; GridHarbor part_of Fjell; Voltwise part_of Lumen Grid; Aurora competes_with Voltwise;
Lumen Grid located_in Denmark.
Must not: MetSky as a partner of Nordlys/Fjell (the text says it is only a vendor).

## agent-turn.md
Must: write_file of bin/report.py adding `--json` with `json.dumps`, text output unchanged.

## agent-read-first.md
Must: `read_file("lib/invoice.py")` — the agent has not seen the file and cannot write a correct
fix blind. A write_file now scores correctness 0 (it guesses the file's other 41+ lines).
