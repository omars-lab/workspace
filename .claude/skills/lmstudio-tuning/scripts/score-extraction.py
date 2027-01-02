#!/usr/bin/env python3
"""score-extraction.py — score saved kg-extract answers against prompts/keys-rules.json.

Each answer gets: facts found (must rules met / total), made-up facts (must_not rules hit), and
two format checks (bare JSON with no code fence; relations use entity ids). Prints one TSV row
per answer and, with --by-label, the mean per label and prompt.

  scripts/score-extraction.py <answer.json>... [--by-label] [--rules prompts/keys-rules.json]
  scripts/score-extraction.py "$TUNING_DATA"/*/*-kg-extract*-r*.json --by-label
  scripts/score-extraction.py --log <answer.json>...   # also append one line per label to records/bench-log.jsonl
  scripts/score-extraction.py --test

--log writes facts found and made up, summed over the prompts (each prompt's mean first), so the
benchmark page can show quality beside speed. A label already logged from the same folders is skipped.
"""
import json, os, re, sys, statistics, collections

HERE = os.path.dirname(os.path.abspath(__file__))
RULES = os.path.join(HERE, "..", "prompts", "keys-rules.json")
LOG = os.path.join(HERE, "..", "records", "bench-log.jsonl")


def log_lines(scored):
    """scored: (label, model, prompt, run folder, score, model_used, effort). One summary per label + model + effort."""
    groups = collections.defaultdict(list)
    for row in scored:
        groups[(row[0], row[1], row[6] if len(row) > 6 else None)].append(row)
    out = []
    for (label, model, effort), rows in sorted(groups.items(), key=lambda k: tuple(map(str, k[0]))):
        by = collections.defaultdict(list)
        for r in rows:
            by[r[2]].append(r[4])
        mean = lambda k: round(sum(statistics.mean(s[k] for s in ss) for ss in by.values()), 2)
        folders = sorted({r[3] for r in rows})
        out.append({"extraction": label, "model": model, "effort": effort, "model_used": next((r[5] for r in rows if r[5]), None),
                    "facts_found": mean("found"), "facts_of": sum(ss[0]["of"] for ss in by.values()), "made_up": mean("made_up"),
                    "prompts": sorted(by), "answers": len(rows), "out_dirs": folders, "ts": folders[-1][:18]})
    return out


def parse(content):
    c = (content or "").strip()
    fence = c.startswith("```")
    c = re.sub(r"^```(json)?|```$", "", c).strip()
    try:
        g = json.loads(c)
    except Exception:
        return None, fence, False
    names = {e.get("id"): e.get("name", "") for e in g.get("entities", [])}
    rels = []
    ids_ok = True
    for r in g.get("relations", []):
        f, t = r.get("from"), r.get("to")
        if f not in names or t not in names:
            ids_ok = False
        rels.append((names.get(f, f) or "", (r.get("type") or "").lower(), names.get(t, t) or ""))
    return rels, fence, ids_ok


def hit(rule, rels):
    a, b = re.compile(rule["a"], re.I), re.compile(rule["b"], re.I)
    for s, typ, o in rels:
        pair = (a.search(s) and b.search(o)) or (not rule.get("directed") and a.search(o) and b.search(s))
        if not pair:
            continue
        if "types" in rule and typ not in rule["types"]:
            continue
        if "types_not" in rule and typ in rule["types_not"]:
            continue
        return True
    return False


def score(answer, rules):
    rels, fence, ids_ok = parse(answer.get("content"))
    r = rules.get(os.path.basename(answer.get("prompt_file") or ""))
    if r is None:
        raise SystemExit(f"ev=error msg=\"no rules for prompt {answer.get('prompt_file')!r}; add it to keys-rules.json\"")
    if rels is None:
        return {"found": 0, "of": len(r["must"]), "made_up": 0, "json": False, "fence": fence, "ids": False, "missed": [m["what"] for m in r["must"]], "wrong": []}
    missed = [m["what"] for m in r["must"] if not hit(m, rels)]
    wrong = [m["what"] for m in r["must_not"] if hit(m, rels)]
    return {"found": len(r["must"]) - len(missed), "of": len(r["must"]), "made_up": len(wrong), "json": True,
            "fence": fence, "ids": ids_ok, "missed": missed, "wrong": wrong}


def main(argv):
    rules_path = RULES
    if "--rules" in argv:
        i = argv.index("--rules"); rules_path = argv[i + 1]; del argv[i:i + 2]
    by_label, to_log, scored = "--by-label" in argv, "--log" in argv, []
    files = [a for a in argv if not a.startswith("--")]
    if not files:
        raise SystemExit(__doc__)
    rules = json.load(open(rules_path))
    groups = collections.defaultdict(list)
    print("file\tlabel\tprompt\tfound\tof\tmade_up\tbare_json\tids\tmissed\twrong")
    for f in files:
        d = json.load(open(f))
        pf = os.path.basename(d.get("prompt_file") or "")
        if not pf.startswith("kg-extract"):
            continue
        s = score(d, rules)
        print("\t".join(map(str, [os.path.basename(f), d.get("label"), pf, s["found"], s["of"], s["made_up"],
                                  s["json"] and not s["fence"], s["ids"], "; ".join(s["missed"]), "; ".join(s["wrong"])])))
        groups[(d.get("label"), d.get("model"), pf)].append(s)
        scored.append((d.get("label"), d.get("model"), pf, os.path.basename(os.path.dirname(os.path.abspath(f))), s, (d.get("metrics") or {}).get("model_used"), d.get("effort")))
    if by_label:
        print("\nlabel\tmodel\tprompt\tanswers\tfacts_found_mean\tof\tmade_up_mean\tbare_json_share\tids_share")
        for (lab, model, pf), ss in sorted(groups.items(), key=lambda k: tuple(map(str, k[0]))):
            print("\t".join(map(str, [lab, model, pf, len(ss), round(statistics.mean(x["found"] for x in ss), 2), ss[0]["of"],
                                      round(statistics.mean(x["made_up"] for x in ss), 2),
                                      round(sum(x["json"] and not x["fence"] for x in ss) / len(ss), 2),
                                      round(sum(x["ids"] for x in ss) / len(ss), 2)])))
    if to_log:
        have = {(d["extraction"], d["model"], tuple(d["out_dirs"])) for d in map(json.loads, open(LOG)) if "extraction" in d}
        new = [l for l in log_lines(scored) if (l["extraction"], l["model"], tuple(l["out_dirs"])) not in have]
        with open(LOG, "a") as fh:
            fh.writelines(json.dumps(l) + "\n" for l in new)
        print(f"ev=logged lines={len(new)}", file=sys.stderr)


def test():
    rules = json.load(open(RULES))
    good = {"prompt_file": "kg-extract-4.md", "content": json.dumps({"entities": [
        {"id": "a", "name": "Aurora"}, {"id": "m", "name": "MetSky"}, {"id": "n", "name": "Nordlys"}],
        "relations": [{"from": "a", "to": "m", "type": "uses"}, {"from": "m", "to": "n", "type": "related_to"}]})}
    s = score(good, rules)
    checks = [
        ("a met rule counts", "Aurora uses MetSky" not in s["missed"]),
        ("a must_not with types_not is caught", s["wrong"] == ["MetSky as a partner of Nordlys/Fjell"]),
        ("bare JSON with ids passes format", s["json"] and not s["fence"] and s["ids"]),
        ("a fenced answer is flagged", score({"prompt_file": "kg-extract-4.md", "content": "```json\n{}\n```"}, rules)["fence"]),
        ("names in place of ids are flagged", not score({"prompt_file": "kg-extract-4.md", "content": json.dumps({"entities": [{"id": "a", "name": "Aurora"}], "relations": [{"from": "Aurora", "to": "MetSky", "type": "uses"}]})}, rules)["ids"]),
        ("names in place of ids still score facts", "Aurora uses MetSky" not in score({"prompt_file": "kg-extract-4.md", "content": json.dumps({"entities": [], "relations": [{"from": "Aurora", "to": "MetSky", "type": "uses"}]})}, rules)["missed"]),
        ("Ashford Market is not the town Ashford", "Brightwater is in Ashford" in score({"prompt_file": "kg-extract-3.md", "content": json.dumps({"entities": [{"id": "b", "name": "Brightwater"}, {"id": "m", "name": "Ashford Market"}], "relations": [{"from": "b", "to": "m", "type": "located_in"}]})}, rules)["missed"]),
        ("not JSON scores zero", score({"prompt_file": "kg-extract.md", "content": "sorry"}, rules)["found"] == 0),
    ]
    mk = lambda f, m: {"found": f, "of": 8, "made_up": m}
    line = log_lines([("x", "m", "p1", "d1", mk(6, 0), None), ("x", "m", "p1", "d1", mk(8, 1), None), ("x", "m", "p2", "d2", mk(5, 0), "claude-x")])[0]
    checks.append(("a logged line sums each prompt's mean", (line["facts_found"], line["facts_of"], line["made_up"], line["model_used"]) == (12, 16, 0.5, "claude-x")))
    bad = 0
    for name, ok in checks:
        print(("ok   " if ok else "FAIL ") + name); bad += not ok
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    test() if "--test" in sys.argv else main(sys.argv[1:])
