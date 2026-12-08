#!/usr/bin/env python3
"""discover.py: find new open models worth testing as the Studio's local Claude Code model.

Lists recent text models from the vendors' own Hugging Face orgs, estimates whether each fits the
Studio's memory budget and at how many bits, says whether a ready-made GGUF or MLX build exists
from a trusted converter, whether we have tested the family before, and how fast it should be
(mixture-of-experts with few active parameters writes like a small model). Also compares the
installed engines (llama.cpp, oMLX) with their latest releases. Prints a ranked Markdown shortlist.

  scripts/discover.py                      # last 60 days, all default vendors
  scripts/discover.py --days 30 --top 10
  scripts/discover.py --vendors Qwen google --no-engines
  scripts/discover.py --test               # self-tests, no network

Network: Hugging Face's public API; GitHub through `gh api`; `ssh mac-studio` for installed engine
versions. Logs ev= lines to stderr.
"""
import argparse, json, os, re, subprocess, sys, time, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone

VENDORS = ["Qwen", "google", "mistralai", "meta-llama", "deepseek-ai", "openai", "zai-org",
           "moonshotai", "microsoft", "nvidia", "ibm-granite", "allenai", "LiquidAI", "baidu",
           "tencent", "MiniMaxAI", "XiaomiMiMo", "inclusionAI", "ByteDance-Seed", "stepfun-ai"]
CONVERTERS = ["lmstudio-community", "ggml-org", "mlx-community", "unsloth"]
TEXT_TAGS = {"text-generation", "image-text-to-text", "any-to-any", None}
# Quantized copies, non-chat models, and domain models (medical, GUI agents, shopping...) that cannot
# stand in for a general coding model.
SKIP = re.compile(r"(fp8|fp4|nvfp4|gptq|awq|int4|int8|bnb|gguf|-mlx|base$|-base-|reward|guard|safety|embed|rerank|ocr|tts|asr|med|gui|vln|ecom|web|decider|sing|audio|speech|robot|drive|image|vision|-vl\b|-vl-|decision)", re.I)
# Another vendor's family name in the model's own name ("ZwZ2-27B-Qwen3.8", "Foo-Llama-3") marks a
# fine-tune of that base. Those are left out: test the base instead.
BASES = {"qwen": "Qwen", "llama": "meta-llama", "gemma": "google", "mistral": "mistralai", "deepseek": "deepseek-ai"}


def finetune_of(model_id):
    org, name = model_id.split("/", 1)
    for word, owner in BASES.items():
        if word in name.lower() and org.lower() != owner.lower():
            return owner
    return None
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
    m = re.search(r"-A(\d+(?:\.\d+)?)B", name)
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
    found = []
    for org in CONVERTERS:
        q = urllib.parse.urlencode({"author": org, "search": family(short), "limit": 20})
        try:
            for m in get(f"https://huggingface.co/api/models?{q}"):
                fmt = "MLX" if org == "mlx-community" or "mlx" in m["id"].lower() else "GGUF"
                found.append(f"{m['id']} ({fmt})")
        except Exception as e:
            log("builds_error", org=org, msg=f'"{e}"')
    return found


def candidates(vendors, days, budget_gb, min_b):
    since = datetime.now(timezone.utc) - timedelta(days=days)
    fields = "&".join(f"expand%5B%5D={f}" for f in ("createdAt", "downloads", "likes", "safetensors", "pipeline_tag", "config"))
    out = []
    for v in vendors:
        try:
            rows = get(f"https://huggingface.co/api/models?author={v}&sort=createdAt&direction=-1&limit=40&{fields}")
        except Exception as e:
            log("vendor_error", vendor=v, msg=f'"{e}"')
            continue
        for m in rows:
            created = datetime.fromisoformat(m.get("createdAt", "1970-01-01T00:00:00.000Z").replace("Z", "+00:00"))
            total = (m.get("safetensors") or {}).get("total") or 0
            if created < since or not total or m.get("pipeline_tag") not in TEXT_TAGS or SKIP.search(m["id"]) or finetune_of(m["id"]):
                continue
            if total < min_b * 1e9:   # too small to stand in for Claude Code's model
                continue
            bits, gb = fit(total, budget_gb)
            out.append({"id": m["id"], "created": created.date().isoformat(), "downloads": m.get("downloads") or 0,
                        "params_b": total / 1e9, "moe": is_moe(m["id"], m.get("config")),
                        "active_b": active_b(m["id"], m.get("config")), "bits": bits, "gb": gb,
                        "speed": speed(m["id"], m.get("config"), total)})
    return out


def rank(rows, tested):
    for r in rows:
        r["tested"] = family(r["id"]) in tested
    order = {"fast": 0, "ok": 1, "slow": 2}
    return sorted(rows, key=lambda r: (r["bits"] is None, r["tested"], order[r["speed"]], -datetime.fromisoformat(r["created"]).toordinal(), -r["downloads"]))


def engines():
    lines = []
    def latest(repo, tag_re):
        """Newest release whose tag matches tag_re (llama.cpp ships its builds as pre-releases tagged b<N>)."""
        try:
            rels = json.loads(subprocess.run(["gh", "api", f"repos/{repo}/releases?per_page=30"], capture_output=True, text=True, timeout=30).stdout)
            rel = next(x for x in rels if re.match(tag_re, x["tag_name"]) and not x.get("draft"))
            return f"{rel['tag_name']} ({rel['published_at'][:10]}{', pre-release' if rel.get('prerelease') else ''})"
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
    lines.append(f"| oMLX | {om} | {latest('jundot/omlx', r'v?\d')} |")
    return lines


def report(rows, top, eng):
    print("## Candidates\n")
    print("Fits = largest bit size whose file fits the memory budget. Speed: fast = mixture of experts with")
    print("12B or fewer active parameters; ok = bigger experts or a dense model up to 32B; slow = dense and larger.\n")
    print("| Model | Released | Params (active) | Fits | Speed | Tested before | Ready builds |")
    print("|---|---|---|---|---|---|---|")
    for r in rows[:top]:
        act = f" ({r['active_b']:g}B)" if r["active_b"] else (" (MoE)" if r["moe"] else "")
        f = f"{r['bits']}-bit, ~{r['gb']:.0f} GB" if r["bits"] else f"no (~{r['gb']:.0f} GB at 4-bit)"
        b = builds(r["id"]) if r["bits"] else []
        bs = "; ".join(b[:4]) + (f"; +{len(b) - 4} more" if len(b) > 4 else "") if b else "none yet"
        print(f"| {r['id']} | {r['created']} | {r['params_b']:.0f}B{act} | {f} | {r['speed']} | {'yes' if r['tested'] else 'no'} | {bs} |")
    if eng:
        print("\n## Engines\n\n| Engine | On the Studio | Latest release |\n|---|---|---|")
        print("\n".join(eng))
        print("\nLM Studio: check the app's update menu and `lms runtime ls`; it has no public release feed.")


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
    print("ok: 9 self-tests passed")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--days", type=int, default=60)
    ap.add_argument("--top", type=int, default=15)
    ap.add_argument("--budget-gb", type=float, default=60, help="model file budget: 72 GB ceiling minus the embedder and KV cache")
    ap.add_argument("--min-b", type=float, default=14, help="smallest model, in billions of parameters, worth testing as the coding model")
    ap.add_argument("--vendors", nargs="+", default=VENDORS)
    ap.add_argument("--no-engines", action="store_true")
    ap.add_argument("--test", action="store_true")
    a = ap.parse_args()
    if a.test:
        return selftest()
    t = time.time()
    rows = rank(candidates(a.vendors, a.days, a.budget_gb, a.min_b), tested_families())
    log("candidates", n=len(rows))
    report(rows, a.top, [] if a.no_engines else engines())
    log("done", secs=round(time.time() - t))


if __name__ == "__main__":
    main()
