#!/usr/bin/env python3
"""self-check.py: find what has gone stale in the local-model skills and in the memory notes about them.

The last step of every run of local-model-discovery and lmstudio-tuning. Reports, never edits:
  drift    studio-baseline.json against what the Studio runs now (read-only, one ssh)
  setup    the files and programs the setups in claude-studio-launch/setups/ need on the Studio
  paths    files the three skills name that no longer exist
  memory   notes linking to a missing note, missing from MEMORY.md, past their review_by date, or
           still open ("not decided", "trial") with no review_by date at all
  age      the last shortlist, and the everyday setup's decision, when they are old

  scripts/self-check.py                 # everything; exit 1 when something needs fixing
  scripts/self-check.py --no-studio     # skip the ssh
  scripts/self-check.py --update        # also write what the Studio runs now to studio-baseline.json
  scripts/self-check.py --test          # self-tests: no network, no ssh

Each finding ends with the fix. Memory folder: --memory, or automation-hub/.claude/memory.
"""
import argparse, glob, json, os, re, subprocess, sys, tempfile
from datetime import date, datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
SKILLS = os.path.normpath(os.path.join(HERE, "..", ".."))
BASELINE = os.path.join(HERE, "..", "studio-baseline.json")
GIT = os.path.expanduser("~/Workspace/git")
OURS = ["local-model-discovery", "lmstudio-tuning", "claude-studio-launch"]
SHORTLIST_DAYS, DECISION_DAYS = 30, 60
OPEN = re.compile(r"not (?:yet )?(?:decided|switched)|still (?:open|[A-Z]\w+'s (?:call|decision))|trial|until deployed|pending", re.I)
LMS = "'/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms'"
PROBE = (f"echo '#engines'; {LMS} runtime ls; echo '#models'; {LMS} ps --json; "
         "echo '#llama'; ls ~/opt/llama.cpp | grep '^b' | sort -V | tail -1; echo '#omlx'; "
         "ls -d ~/opt/omlx/*/.venv/lib/python*/site-packages/omlx-*.dist-info | sed 's/.*omlx-//; s/.dist-info//' | sort -V | tail -1")


def log(ev, **kw):
    print(f"{datetime.now(timezone.utc):%Y-%m-%dT%H:%M:%SZ} ev={ev} " + " ".join(f"{k}={v}" for k, v in kw.items()), file=sys.stderr)


def parse_probe(text):
    part, cur = {}, None
    for line in text.splitlines():
        if line.startswith("#"):
            cur = line[1:].strip(); part[cur] = []
        elif cur:
            part[cur].append(line)
    try:
        kept = sorted(m.get("identifier") or m.get("modelKey") for m in json.loads("\n".join(part.get("models", [])) or "[]"))
    except ValueError:
        kept = []
    one = lambda k: next((l.strip() for l in part.get(k, []) if l.strip()), None)
    return {"lmstudio_engines": sorted(l.split()[0] for l in part.get("engines", []) if "✓" in l),
            "kept_models": kept, "llama_cpp": one("llama"), "omlx": one("omlx")}


def drift(base, now):
    if not base.get("checked"):
        return ["studio-baseline.json was never filled in. Fix: run with --update"]
    return [f"{k}: {base.get(k)} on {base['checked']}, now {now[k]}. Fix: re-measure today's setup if an engine changed, then --update"
            for k in ("lmstudio_engines", "kept_models", "llama_cpp", "omlx") if base.get(k) != now[k]]


def frontmatter(text):
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    return (m.group(1), text[m.end():]) if m else ("", text)


def check_memory(folder, today, about=None):
    """about: only judge the open-question rule on notes matching this; broken links are checked everywhere."""
    out, notes = [], {}
    for f in sorted(glob.glob(os.path.join(folder, "*.md"))):
        if os.path.basename(f) != "MEMORY.md":
            notes[os.path.basename(f)] = open(f, encoding="utf-8").read()
    names = {f[:-3] for f in notes} | {m.group(1).strip() for t in notes.values() for m in [re.search(r"^name:\s*(.+)$", t, re.M)] if m}
    # a note may also point at one of the repo's own skills by name
    names |= {os.path.basename(d) for d in glob.glob(os.path.join(folder, "..", "skills", "*"))}
    idx_path = os.path.join(folder, "MEMORY.md")
    index = open(idx_path, encoding="utf-8").read() if os.path.exists(idx_path) else ""
    for f in re.findall(r"\]\(([^)]+\.md)\)", index):
        if f not in notes:
            out.append(f"MEMORY.md lists {f}, which does not exist. Fix: remove the line or restore the note")
    for f, text in notes.items():
        head, body = frontmatter(text)
        if f"({f})" not in index:
            out.append(f"{f} is not listed in MEMORY.md. Fix: add its line")
        for link in sorted(set(re.findall(r"\[\[([^\]|#]+)", body))):
            if link not in names:
                out.append(f"{f} links to [[{link}]], which does not exist. Fix: write that note or drop the link")
        due = re.search(r"^\s*review_by:\s*\"?(\d{4}-\d\d-\d\d)", head, re.M)
        if due and date.fromisoformat(due.group(1)) < today:
            out.append(f"{f} was due for review on {due.group(1)}. Fix: check its facts, record the outcome, set a new date or remove it")
        elif not due and OPEN.search(body) and (about is None or about.search(text)):
            out.append(f"{f} still describes something open and has no review_by date. Fix: record the outcome, or add review_by: YYYY-MM-DD under metadata")
    return out


def check_paths(skills_dir, names, tracked):
    """Files named in backticks: this repo's skills, and automation-hub/... against what is on its main."""
    out = []
    for s in names:
        p = os.path.join(skills_dir, s, "SKILL.md")
        if not os.path.exists(p):
            out.append(f"{s}: no SKILL.md"); continue
        text = open(p, encoding="utf-8").read()
        for ref in sorted(set(re.findall(r"(?<![\w/.-])((?:automation-hub/|scripts/|records/|prompts/|setups/)[\w./-]+\.(?:md|py|sh|jsonl|json|conf)\b)", text))):
            if "YYYY" in ref:
                continue
            if ref.startswith("automation-hub/"):
                ok = tracked is None or ref.split("/", 1)[1] in tracked
            else:
                ok = any(os.path.exists(os.path.join(skills_dir, o, ref)) for o in names) or (tracked is not None and ref in tracked)
            if not ok:
                out.append(f"{s}/SKILL.md names {ref}, which does not exist. Fix: correct the path or the text")
    return out


def check_age(skills_dir, today):
    out = []
    lists = sorted(re.findall(r"(\d{4}-\d\d-\d\d)", " ".join(os.listdir(os.path.join(skills_dir, "local-model-discovery", "shortlists")))))
    if not lists or (today - date.fromisoformat(lists[-1])).days > SHORTLIST_DAYS:
        out.append(f"the last shortlist is {lists[-1] if lists else 'missing'}. Fix: run local-model-discovery")
    cur = json.load(open(os.path.join(skills_dir, "claude-studio-launch", "current-setup.json")))
    if (today - date.fromisoformat(cur["decided"])).days > DECISION_DAYS:
        out.append(f"the everyday setup was decided {cur['decided']}. Fix: re-measure it against the shortlist's top pick")
    return out


def setup_files(skills_dir):
    found = {}
    for f in sorted(glob.glob(os.path.join(skills_dir, "claude-studio-launch", "setups", "*.json"))):
        d = json.load(open(f)).get("omlx") or {}
        for k in ("bin", "model_dir"):
            if d.get(k):
                found.setdefault(d[k], []).append(os.path.basename(f))
    return found


def ssh(cmd):
    r = subprocess.run(["ssh", "-o", "ConnectTimeout=8", "-o", "BatchMode=yes", "mac-studio", cmd], capture_output=True, text=True, timeout=45)
    if r.returncode == 255:
        raise RuntimeError(r.stderr.strip()[:200] or "ssh failed")
    return r.stdout


def hub_files():
    hub = os.path.join(GIT, "automation-hub")
    r = subprocess.run(["git", "-C", hub, "ls-tree", "-r", "--name-only", "origin/main"], capture_output=True, text=True)
    return set(r.stdout.split("\n")) if r.returncode == 0 else None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--memory", default=os.path.join(GIT, "automation-hub", ".claude", "memory"))
    ap.add_argument("--no-studio", action="store_true"); ap.add_argument("--update", action="store_true"); ap.add_argument("--test", action="store_true")
    a = ap.parse_args()
    if a.test:
        return selftest()
    today, groups = date.today(), {}
    tracked = hub_files()
    groups["paths"] = check_paths(SKILLS, OURS, tracked) + ([] if tracked else ["automation-hub's main could not be read, so its paths were not checked. Fix: git fetch there"])
    groups["memory"] = check_memory(a.memory, today, re.compile("lmstudio|lm studio|omlx|qwen|local model", re.I)) if os.path.isdir(a.memory) else [f"no memory folder at {a.memory}. Fix: pass --memory"]
    groups["age"] = check_age(SKILLS, today)
    if a.no_studio:
        groups["studio"] = []
        print("Studio: not checked (--no-studio)")
    else:
        try:
            now = parse_probe(ssh(PROBE))
            base = json.load(open(BASELINE))
            groups["drift"] = drift(base, now) if base.get("checked") or not a.update else []
            need = setup_files(SKILLS)
            miss = ssh("; ".join(f"[ -e {p} ] || echo '{p}'" for p in need)).split() if need else []
            groups["setup"] = [f"{p} is missing on the Studio (needed by {', '.join(need[p])}). Fix: reinstall it or correct the setup file" for p in miss]
            if a.update:
                old = json.load(open(BASELINE)); old.update(now, checked=today.isoformat())
                json.dump(old, open(BASELINE, "w"), indent=2); open(BASELINE, "a").write("\n")
                log("baseline_written", path=os.path.relpath(BASELINE))
        except Exception as e:
            groups["studio"] = [f"the Studio could not be read ({e}). Fix: check `ssh mac-studio`, or pass --no-studio"]
    n = 0
    for g, items in groups.items():
        for i in items:
            n += 1; print(f"- **{g}** {i}")
    print(f"\n{n} thing(s) to fix" if n else "\nNothing stale found")
    return 1 if n else 0


def selftest():
    t = date(2027, 1, 2)
    now = parse_probe("#engines\nllama@2.90.0   ✓  GGUF\nllama@2.83.0      GGUF\n#models\n[{\"identifier\":\"b\"},{\"identifier\":\"a\"}]\n#llama\nb1\n#omlx\n0.8.5\n")
    assert now == {"lmstudio_engines": ["llama@2.90.0"], "kept_models": ["a", "b"], "llama_cpp": "b1", "omlx": "0.8.5"}, now
    assert "never filled" in drift({"checked": None}, now)[0]
    assert drift({**now, "checked": "2026-12-08"}, now) == []
    assert len(drift({**now, "checked": "2026-12-08", "lmstudio_engines": ["llama@2.83.0"]}, now)) == 1
    with tempfile.TemporaryDirectory() as d:
        w = lambda n, s: open(os.path.join(d, n), "w").write(s)
        w("MEMORY.md", "- [A](a.md)\n- [Gone](gone.md)\n- [C](c.md)\n- [D](d.md)\n")
        w("a.md", "---\nname: note-a\nmetadata:\n  review_by: 2026-12-15\n---\nsee [[c]] and [[nope]]\n")
        w("b.md", "---\nname: b\n---\nplain\n")
        w("c.md", "---\nname: c\n---\nqwen: on trial for a week\n")
        w("d.md", "---\nname: d\nmetadata:\n  review_by: 2027-02-01\n---\nqwen: on trial, see [[note-a]]\n")
        got = check_memory(d, t, re.compile("qwen"))
        for want in ("gone.md", "b.md is not listed", "[[nope]]", "a.md was due", "c.md still describes"):
            assert sum(want in g for g in got) == 1, (want, got)
        assert len(got) == 5, got
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, "s", "scripts")); open(os.path.join(d, "s", "scripts", "x.sh"), "w").close()
        open(os.path.join(d, "s", "SKILL.md"), "w").write("`scripts/x.sh` `scripts/gone.sh` `automation-hub/docs/a.md` `automation-hub/docs/b.md` `records/YYYY-MM-DD-x.md`")
        got = check_paths(d, ["s"], {"docs/a.md"})
        assert len(got) == 2 and "gone.sh" in got[1] + got[0] and "docs/b.md" in got[0] + got[1], got
    print("ok: self-tests passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
