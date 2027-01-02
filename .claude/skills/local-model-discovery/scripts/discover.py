#!/usr/bin/env python3
"""discover.py: find new open models worth testing as the Studio's local Claude Code model.

Lists recent text models from the vendors' own Hugging Face orgs AND from whatever is trending there
(a fixed vendor list cannot see a new lab, or an old lab's new org), estimates whether each fits the
Studio's memory budget and at how many bits, says whether a ready-made GGUF or MLX build exists
from a trusted converter, whether we have tested the family before, and how fast it should be
(mixture-of-experts with few active parameters writes like a small model). Also compares the
installed engines (llama.cpp, oMLX, LM Studio's own) with their latest releases. Prints a ranked
Markdown shortlist, then every recent model it left out with the reason, so nothing drops silently.

  scripts/discover.py                      # last 60 days, all default vendors
  scripts/discover.py --days 30 --top 10
  scripts/discover.py --vendors Qwen google --no-engines
  scripts/discover.py --test               # self-tests, no network

Network: Hugging Face's public API; GitHub through `gh api`; `ssh mac-studio` for installed engine
versions. Logs ev= lines to stderr.
"""
import argparse, json, os, re, subprocess, sys, time, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone

VENDORS = ["Qwen", "google", "mistralai", "meta-llama", "meta-models", "deepseek-ai", "openai", "zai-org",
           "moonshotai", "microsoft", "nvidia", "ibm-granite", "allenai", "LiquidAI", "baidu",
           "tencent", "MiniMaxAI", "XiaomiMiMo", "inclusionAI", "ByteDance-Seed", "stepfun-ai",
           "thinkingmachines", "openbmb", "arcee-ai", "Agnes-AI", "CohereLabs",
           "RecursiveSI", "Nanbeige", "ornith-ai", "Aleph-Alpha", "KRAFTON"]
CONVERTERS = ["lmstudio-community", "ggml-org", "mlx-community", "unsloth"]
TEXT_TAGS = {"text-generation", "image-text-to-text", "any-to-any", None}
# Quantized copies, non-chat models, and domain models (medical, GUI agents, shopping...) that cannot
# stand in for a general coding model. Matched on whole name parts (between - _ .), never inside a
# word: "med" once hid every "Medium" and "web", "sing" and "gui" hid ordinary names.
SKIP = re.compile(r"(?:^|[-_.])(?:fp8|fp4|mxfp4|nvfp4|gptq|awq|int4|int8|bnb|gguf|mlx|executorch|litert|onnx|base|midtrain|sft|reward|safety|"
                  r"\w*guard\w*|\w*embed\w*|\w*rerank\w*|\w*ocr\w*|\w*tts\w*|\w*asr|med(?!ium)\w*|gui|vln|ecom|web|"
                  r"decider|decision|sing\w*|audio|speech|robot\w*|drive|image|vision|vl|merge|uncensored|abliterated)(?=$|[-_.])", re.I)
# Another vendor's family name in the model's own name ("ZwZ2-27B-Qwen3.8", "Foo-Llama-3") marks a
# fine-tune of that base. Those are left out: test the base instead.
BASES = {"qwen": "Qwen", "llama": "meta-llama", "gemma": "google", "mistral": "mistralai", "deepseek": "deepseek-ai"}


def finetune_of(model_id, tags=()):
    """Who this model was tuned from, when that is another org: the card's base_model tag first, then the name."""
    org, name = model_id.split("/", 1)
    for t in tags or ():
        m = re.match(r"base_model:(?:finetune|merge|adapter|quantized):([^/]+)/(.+)", t)
        if m and m.group(1).lower() != org.lower():
            return f"{m.group(1)}/{m.group(2)}"
    for word, owner in BASES.items():
        if word in name.lower() and org.lower() != owner.lower():
            return owner
    return None


def size_from_name(model_id):
    """Total parameters read from a name like NemoChonk-Nano-95B-A7B, for cards that list no count."""
    m = re.search(r"(?:^|[-_])(\d+(?:\.\d+)?)B(?=$|[-_.A])", model_id.split("/", 1)[1])
    return float(m.group(1)) * 1e9 if m else 0


WORKERS = 8   # requests at once: enough to finish in seconds, few enough to stay polite
HERE = os.path.dirname(os.path.abspath(__file__))
RECORDS = os.path.join(HERE, "..", "..", "lmstudio-tuning", "records")


def log(ev, **kw):
    kv = " ".join(f"{k}={v}" for k, v in kw.items())
    print(f"{datetime.now(timezone.utc):%Y-%m-%dT%H:%M:%SZ} pid={os.getpid()} ev={ev} {kv}", file=sys.stderr)


def get(url):
    log("http_start", url=url.split("?")[0])
    with urllib.request.urlopen(url, timeout=30) as r:
        out = json.load(r)
    log("http_done")
    return out


def active_b(name, config):
    """Active parameters in billions for a mixture-of-experts name like Qwen4-35B-A3B, else None."""
    m = re.search(r"(?:-|\dB)A(\d+(?:\.\d+)?)B", name)   # Qwen4-35B-A3B and Agent-Venus-35BA3B
    return float(m.group(1)) if m else None


def is_moe(name, config):
    mt = ((config or {}).get("model_type") or "").lower()
    return active_b(name, config) is not None or "moe" in mt


def fit(total_params, budget_gb):
    """Largest bit size (8, 6, 4) whose file fits the budget, and that file's estimated size."""
    for bits in (8, 6, 4):
        gb = total_params * bits / 8 * 1.12 / 1e9
        if gb <= budget_gb:
            return bits, gb
    return None, total_params * 4 / 8 * 1.12 / 1e9


def speed(name, config, total_params):
    a = active_b(name, config)
    if a is not None:
        return "fast" if a <= 12 else "ok"
    if is_moe(name, config):
        return "ok"
    b = total_params / 1e9
    return "ok" if b <= 32 else "slow"


def tested_families():
    text = ""
    if os.path.isdir(RECORDS):
        for f in os.listdir(RECORDS):
            if f.endswith(".md"):
                text += open(os.path.join(RECORDS, f), encoding="utf-8").read().lower()
    return text


def family(name):
    """Qwen4-35B-A3B-Instruct-2512 -> qwen4-35b-a3b: the part that names the model and its size."""
    n = name.split("/")[-1].lower()
    n = re.sub(r"-(instruct|chat|it|thinking|preview|\d{4}).*$", "", n)
    return n


def builds(name):
    short = name.split("/")[-1]
    def one(org):
        q = urllib.parse.urlencode({"author": org, "search": family(short), "limit": 20})
        try:
            return [f"{m['id']} ({'MLX' if org == 'mlx-community' or 'mlx' in m['id'].lower() else 'GGUF'})"
                    for m in get(f"https://huggingface.co/api/models?{q}")]
        except Exception as e:
            log("builds_error", org=org, msg=f'"{e}"')
            return [f"{org}: could not be read"]
    with ThreadPoolExecutor(len(CONVERTERS)) as pool:
        return [b for found in pool.map(one, CONVERTERS) for b in found]


FIELDS = "&".join(f"expand%5B%5D={f}" for f in ("createdAt", "downloads", "likes", "safetensors", "pipeline_tag", "config", "tags"))


def why_left_out(m, since, min_b):
    """(reason, total parameters, size came from the name). Reason None means: a candidate."""
    created = datetime.fromisoformat(m.get("createdAt", "1970-01-01T00:00:00.000Z").replace("Z", "+00:00"))
    total = (m.get("safetensors") or {}).get("total") or 0
    from_name = not total
    total = total or size_from_name(m["id"])
    if created < since:
        return "old", total, from_name
    if m.get("pipeline_tag") not in TEXT_TAGS:
        return "not a text model", total, from_name
    if SKIP.search(m["id"].split("/", 1)[1]):
        return "quantized copy, base, or single-purpose model", total, from_name
    base = finetune_of(m["id"], m.get("tags"))
    if base:
        return f"built on {base}", total, from_name
    if not total:
        return "size unknown: no parameter count on the card or in the name", total, from_name
    if total < min_b * 1e9:
        return f"smaller than {min_b:g}B", total, from_name
    return None, total, from_name


def candidates(vendors, days, budget_gb, min_b, trending=200):
    """(rows, left_out, problems). problems are gaps in the search itself: a failed or cut-off listing."""
    since = datetime.now(timezone.utc) - timedelta(days=days)
    limit, pages, problems = 100, [], []
    def listing(query):
        try:
            return get(f"https://huggingface.co/api/models?{query}&direction=-1&{FIELDS}")
        except Exception as e:
            return e
    with ThreadPoolExecutor(WORKERS) as pool:
        trend_job = pool.submit(listing, f"sort=trendingScore&limit={trending}") if trending else None
        listed = list(pool.map(listing, [f"author={v}&sort=createdAt&limit={limit}" for v in vendors]))
    for v, rows in zip(vendors, listed):
        if isinstance(rows, Exception):
            e = rows
            log("vendor_error", vendor=v, msg=f'"{e}"')
            problems.append(f"{v}: could not be listed ({e})")
            continue
        if not rows:
            problems.append(f"{v}: no models at all; the org may have moved or been renamed")
        elif len(rows) == limit and datetime.fromisoformat(rows[-1]["createdAt"].replace("Z", "+00:00")) > since:
            problems.append(f"{v}: more than {limit} new models, older ones in the window not read; run --vendors {v} --days 14")
        pages.append((rows, False))
    if trend_job:
        rows = trend_job.result()
        if isinstance(rows, Exception):
            log("trending_error", msg=f'"{rows}"')
            problems.append(f"trending list could not be read ({rows}): labs outside the vendor list are NOT covered")
        else:
            pages.append((rows, True))
    out, left, seen, known = [], [], set(), {v.lower() for v in vendors}
    for rows, trend in pages:
        for m in rows:
            if m["id"] in seen:
                continue
            seen.add(m["id"])
            reason, total, from_name = why_left_out(m, since, min_b)
            org = m["id"].split("/")[0]
            new_org = org.lower() not in known
            if reason:
                if reason != "old" and not (trend and reason == "not a text model"):
                    left.append((m["id"], m["createdAt"][:10], reason))
                continue
            bits, gb = fit(total, budget_gb)
            out.append({"id": m["id"], "created": m["createdAt"][:10], "downloads": m.get("downloads") or 0,
                        "params_b": total / 1e9, "moe": is_moe(m["id"], m.get("config")), "new_org": new_org,
                        "from_name": from_name, "active_b": active_b(m["id"], m.get("config")), "bits": bits, "gb": gb,
                        "speed": speed(m["id"], m.get("config"), total)})
    return out, left, problems


def rank(rows, tested):
    for r in rows:
        r["tested"] = family(r["id"]) in tested
    order = {"fast": 0, "ok": 1, "slow": 2}
    return sorted(rows, key=lambda r: (r["bits"] is None, r["tested"], order[r["speed"]], -datetime.fromisoformat(r["created"]).toordinal(), -r["downloads"]))


def engines():
    lines = []
    def latest(repo, tag_re):
        """Newest release whose tag matches tag_re. oMLX does not flag its candidates as pre-releases, so the tag decides."""
        try:
            rels = json.loads(subprocess.run(["gh", "api", f"repos/{repo}/releases?per_page=30"], capture_output=True, text=True, timeout=30).stdout)
            rel = next(x for x in rels if re.match(tag_re, x["tag_name"]) and not x.get("draft"))
            return f"{rel['tag_name']} ({rel['published_at'][:10]})"
        except Exception as e:
            log("release_error", repo=repo, msg=f'"{e}"')
            return "?"
    def studio(cmd):
        try:
            return subprocess.run(["ssh", "-o", "ConnectTimeout=5", "-o", "BatchMode=yes", "mac-studio", cmd],
                                  capture_output=True, text=True, timeout=30).stdout.strip()
        except Exception as e:
            log("ssh_error", msg=f'"{e}"')
            return "?"
    lc = studio("ls ~/opt/llama.cpp 2>/dev/null | grep '^b' | sort -V | tail -1") or "none"
    om = studio("ls -d ~/opt/omlx/*/.venv/lib/python3.12/site-packages/omlx-*.dist-info 2>/dev/null | sed 's/.*omlx-//; s/.dist-info//' | sort -V | tail -1") or "none"
    lines.append(f"| llama.cpp (llama-server) | {lc} | {latest('ggml-org/llama.cpp', r'b\d+$')} |")
    lines.append(f"| oMLX | {om} | {latest('jundot/omlx', r'v?[0-9.]+$')} final; newest of any kind {latest('jundot/omlx', r'v?[0-9]')} |")
    lms = "'/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms' runtime ls"
    rt = [l.split()[0] for l in studio(lms).splitlines() if "✓" in l]
    lines.append(f"| LM Studio engines (selected) | {', '.join(rt) or '?'} | no public feed: `lms runtime update --all --dry-run` on the Studio |")
    return lines


def report(rows, top, eng, left=(), problems=()):
    print("## Candidates\n")
    print("Fits = largest bit size whose file fits the memory budget. Speed: fast = mixture of experts with")
    print("12B or fewer active parameters; ok = bigger experts or a dense model up to 32B; slow = dense and larger.\nA ? after the size means it was read from the name; check the real files.\n")
    print("| Model | Released | Params (active) | Fits | Speed | Tested before | Ready builds |")
    print("|---|---|---|---|---|---|---|")
    shown = rows[:top]
    with ThreadPoolExecutor(4) as pool:
        ready = list(pool.map(lambda r: builds(r["id"]) if r["bits"] else [], shown))
    for r, b in zip(shown, ready):
        act = f" ({r['active_b']:g}B)" if r["active_b"] else (" (MoE)" if r["moe"] else "")
        f = f"{r['bits']}-bit, ~{r['gb']:.0f} GB" if r["bits"] else f"no (~{r['gb']:.0f} GB at 4-bit)"
        bs = "; ".join(b[:4]) + (f"; +{len(b) - 4} more" if len(b) > 4 else "") if b else "none yet"
        new = " (org not on our vendor list)" if r.get("new_org") else ""
        size = f"{r['params_b']:.0f}B{'?' if r.get('from_name') else ''}"
        print(f"| {r['id']}{new} | {r['created']} | {size}{act} | {f} | {r['speed']} | {'yes' if r['tested'] else 'no'} | {bs} |")
    if eng:
        print("\n## Engines\n\n| Engine | On the Studio | Latest release |\n|---|---|---|")
        print("\n".join(eng))
    if problems:
        print("\n## Gaps in this search\n")
        print("\n".join(f"- {p}" for p in problems))
    if left:
        print("\n## Left out, and why\n")
        by = {}
        for mid, created, reason in left:
            by.setdefault(reason, []).append(f"{mid} ({created})")
        for reason, ids in sorted(by.items()):
            print(f"- **{reason}** ({len(ids)}): " + ", ".join(ids[:12]) + (f", and {len(ids) - 12} more" if len(ids) > 12 else ""))


def selftest():
    assert active_b("Qwen/Qwen4-35B-A3B", {}) == 3.0
    assert active_b("google/gemma-4-31b-it", {}) is None
    assert is_moe("x/Foo-30B", {"model_type": "foo_moe"})
    assert fit(35e9, 60)[0] == 8 and fit(56.8e9, 60)[0] == 6 and fit(120e9, 60)[0] is None
    assert speed("Qwen/Qwen4-35B-A3B", {}, 56.8e9) == "fast" and speed("x/Dense-70B", {}, 70e9) == "slow"
    assert family("Qwen/Qwen4-35B-A3B-Instruct-2512") == "qwen4-35b-a3b"
    assert SKIP.search("Qwen/Qwen4-35B-A3B-FP8") and not SKIP.search("Qwen/Qwen4-35B-A3B")
    assert SKIP.search("MiniMaxAI/MiniMax-H3-Image-PE") and SKIP.search("tencent/WeMM-Decision-27B")
    assert finetune_of("inclusionAI/ZwZ2-27B-Qwen3.8") == "Qwen" and finetune_of("Qwen/Qwen4-35B-A3B") is None
    # Each of these was missed or misread by the 2026-12 version.
    assert active_b("inclusionAI/Agent-Venus-35BA3B", {}) == 3.0
    assert finetune_of("inclusionAI/Agent-Venus-35BA3B", ["base_model:finetune:Qwen/Qwen4-35B-A3B"]) == "Qwen/Qwen4-35B-A3B"
    assert finetune_of("thinkingmachines/Inkling-2-Mini", ["base_model:finetune:thinkingmachines/Inkling-2-Mini-Base"]) is None
    assert not SKIP.search("Mistral-Medium-4") and not SKIP.search("Single-30B".replace("Single", "Webster")) and SKIP.search("MedGemma-27B")
    assert SKIP.search("Neo-Flash-Base") and SKIP.search("gpt-oss-safeguard-20b")
    assert size_from_name("mistralai/NemoChonk-Nano-95B-A7B-Preview") == 95e9 and size_from_name("x/NoSize") == 0
    row = {"id": "mistralai/NemoChonk-Nano-95B-A7B-Preview", "createdAt": "2026-12-16T00:00:00.000Z", "pipeline_tag": "image-text-to-text"}
    then = datetime(2026, 12, 1, tzinfo=timezone.utc)
    assert why_left_out(row, then, 14) == (None, 95e9, True)
    assert why_left_out({**row, "id": "x/NoSize"}, then, 14)[0].startswith("size unknown")
    assert re.match(r"v?[0-9.]+$", "v0.8.9") and not re.match(r"v?[0-9.]+$", "v0.8.10rc1") and not re.match(r"v?[0-9.]+$", "v0.8.10.dev2")
    print("ok: self-tests passed")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--days", type=int, default=60)
    ap.add_argument("--top", type=int, default=15)
    ap.add_argument("--budget-gb", type=float, default=60, help="model file budget: 72 GB ceiling minus the embedder and KV cache")
    ap.add_argument("--min-b", type=float, default=14, help="smallest model, in billions of parameters, worth testing as the coding model")
    ap.add_argument("--vendors", nargs="+", default=VENDORS)
    ap.add_argument("--trending", type=int, default=200, help="how many trending models to read for labs not on the vendor list (0 = none)")
    ap.add_argument("--no-engines", action="store_true")
    ap.add_argument("--test", action="store_true")
    a = ap.parse_args()
    if a.test:
        return selftest()
    t = time.time()
    with ThreadPoolExecutor(1) as pool:
        eng = pool.submit(lambda: [] if a.no_engines else engines())
        found, left, problems = candidates(a.vendors, a.days, a.budget_gb, a.min_b, a.trending)
    rows = rank(found, tested_families())
    log("candidates", n=len(rows))
    report(rows, a.top, eng.result(), left, problems)
    log("done", secs=round(time.time() - t))


if __name__ == "__main__":
    main()
