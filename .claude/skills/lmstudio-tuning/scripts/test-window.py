#!/usr/bin/env python3
"""test-window.py: run one A/B round on the Studio, start to finish, and put everything back.

  scripts/test-window.py windows/2027-01-02.json --long <long-prompt.md> [--only ID ...] [--runs 1]
  scripts/test-window.py windows/2027-01-02.json --plan     # checks only, changes nothing

For each setup in the file: serve it, check it answers and calls tools, measure speed
(compare-setup.sh), quality (the four extraction texts, scored and logged) and the three hard coding
tasks in Claude Code. Everything lands in records/bench-log.jsonl under the setup's id.

NEEDS OMAR'S GO FOR THIS WINDOW: it takes the local model offline and pauses jobs he runs.

While it runs the Studio has ONE model server. The kept models, LM Studio's API (so nothing can load a
model on demand), the keep-loaded job and the pull request tests are paused, and a guard on the
Studio stops the test server if wired memory passes GUARD_GIB (74). All of it is restored at the end,
also after an error or Ctrl-C. The test server uses its own settings folder (~/.omlx-window).
"""
import argparse, json, os, shlex, signal, sqlite3, subprocess, sys, time, urllib.request
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
HOST, PORT, IP = "mac-studio", 1235, os.environ.get("STUDIO_IP", "192.168.1.131")
GUARD_GIB, LOAD_MAX = 74, 12
LMS = "'/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms'"
JOBS = ["com.automationhub.lmstudio-warm", "com.automationhub.studio-ci"]
WIRED = "vm_stat | awk '/page size/{p=$8} /wired/{gsub(/\\./,\"\",$4); printf \"%.1f\", $4*p/1073741824}'"

# runs on the Studio beside the test server, stops that one process if memory runs out, and ends with it
GUARD = f"""while kill -0 "$1" 2>/dev/null; do
  w=$({WIRED})
  if [ "${{w%.*}}" -ge {GUARD_GIB} ]; then echo "$(date -u +%FT%TZ) ev=guard_stop pid=$1 wired_gib=$w" >> ~/Library/Logs/AutomationHub/omlx-window-guard.log; kill -9 "$1"; fi
  sleep 3
done
"""


def log(ev, **kw):
    print(f"{datetime.now(timezone.utc):%Y-%m-%dT%H:%M:%SZ} pid={os.getpid()} ev={ev} " + " ".join(f"{k}={shlex.quote(str(v))}" for k, v in kw.items()), file=sys.stderr, flush=True)


def ssh(cmd, stdin="", check=True, timeout=120):
    r = subprocess.run(["ssh", "-o", "ConnectTimeout=8", "-o", "BatchMode=yes", HOST, cmd], input=stdin, capture_output=True, text=True, timeout=timeout)
    if check and r.returncode:
        raise RuntimeError(f"on the Studio: {r.stderr.strip()[-300:] or r.stdout.strip()[-300:] or r.returncode}")
    return r.stdout.strip()


def router_key(provider):
    db = os.path.expanduser("~/.claude-code-router/config.sqlite")
    cfg = json.loads(sqlite3.connect(db).execute("select value_json from app_config where key='default'").fetchone()[0])
    return next(p.get("api_key", "") for p in cfg["Providers"] if p["name"] == provider)


def ask(base, key, body, path="/v1/chat/completions"):
    req = urllib.request.Request(base + path, data=json.dumps(body).encode() if body else None, headers={"content-type": "application/json", "authorization": f"Bearer {key}"})
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.load(r)


def preflight(conf, setups):
    bad = []
    need = [f"~/opt/models/mlx/{d}" for s in setups for d in (s.get("dir"), s.get("draft")) if d] + [f"~/opt/omlx/v{conf['omlx']}-wheel/.venv/bin/omlx"]
    missing = ssh("; ".join(f"[ -e {p} ] || echo '{p}'" for p in need))
    bad += [f"missing on the Studio: {p} (fix: scripts/prepare-candidate.sh)" for p in missing.split()]
    if ssh("pgrep -f 'hf download' || true"): bad.append("a model download is still running on the Studio")
    if ssh("pgrep -f omlx-server || true"): bad.append("an oMLX server is already running on the Studio")
    if int(ssh("df -g ~ | tail -1").split()[3]) < 40: bad.append("less than 40 GB free on the Studio")
    try: urllib.request.urlopen("http://127.0.0.1:3457/health", timeout=3)
    except Exception: bad.append("the router is not up (fix: ccr start --no-open under Node 22)")
    return bad


def pause():
    log("pause", jobs=",".join(JOBS))
    for j in JOBS:
        ssh(f"launchctl bootout gui/$(id -u)/{j} 2>/dev/null || true")


def wait_quiet(minutes=20):
    for _ in range(minutes * 4):
        load = float(ssh("sysctl -n vm.loadavg").split()[1])
        if load < LOAD_MAX:
            return log("quiet", load=load)
        log("waiting_for_quiet", load=load); time.sleep(15)
    raise RuntimeError(f"the Studio's load stayed above {LOAD_MAX}; see `ps -Ao pcpu,comm -r` there")


def stop_omlx():
    """Stop only the server this script started, by the process id it saved."""
    left = ssh(f"p=$(cat ~/.omlx-window/pid 2>/dev/null) || exit 0; kill $p 2>/dev/null; for _ in $(seq 1 30); do kill -0 $p 2>/dev/null || break; sleep 1; done; "
               f"kill -9 $p 2>/dev/null; sleep 1; rm -f ~/.omlx-window/pid; lsof -nP -ti tcp:{PORT} -sTCP:LISTEN || true")
    if left: raise RuntimeError(f"process {left} still listens on port {PORT}")


def restore():
    log("restore_start")
    for name, step in (("omlx", stop_omlx), ("lmstudio", lambda: ssh(f"{LMS} server start --port 1234 --bind 0.0.0.0")),
                       ("jobs", lambda: [ssh(f"launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/{j}.plist 2>/dev/null; launchctl print gui/$(id -u)/{j} >/dev/null") for j in JOBS])):
        try: step(); log("restored", what=name)
        except Exception as e: log("restore_failed", what=name, msg=e, fix="do this step by hand")
    for _ in range(40):
        try:
            up = ssh(f"launchctl kickstart gui/$(id -u)/{JOBS[0]} 2>/dev/null; {LMS} ps --json")
            if "qwen3.6-35b-a3b-mtp" in up and "embedding" in up: break
        except Exception: pass
        time.sleep(6)
    else:
        log("restore_failed", what="kept models", fix="run scripts/lmstudio/warm-model.sh on the Studio"); return
    log("restore_ok", wired_gib=ssh(WIRED))


def serve(conf, s, key):
    st = {**s["settings"], "force_sampling": False}
    if s.get("draft"):
        st.update(dflash_enabled=True, dflash_draft_model=ssh(f"echo ~/opt/models/mlx/{s['draft']}"))
    ssh(f"mkdir -p ~/.omlx-window && cat > ~/.omlx-window/model_settings.json", json.dumps({"version": 3, "models": {s["model"]: st}}, indent=1))
    d = f"~/opt/models/omlx-window-{s['id']}"
    ssh(f"mkdir -p {d} && ln -sfn ~/opt/models/mlx/{s['dir']} {d}/{s['model']}")
    ssh(f"read -r K; nohup ~/opt/omlx/v{conf['omlx']}-wheel/.venv/bin/omlx serve --base-path ~/.omlx-window --model-dir {d} --host 0.0.0.0 --port {PORT} --api-key \"$K\" "
        f"--memory-guard-gb 64 --max-concurrent-requests 4 --paged-ssd-cache-dir ~/.omlx-window/cache --paged-ssd-cache-max-size 20GB --headless > ~/Library/Logs/AutomationHub/omlx-window-{s['id']}.log 2>&1 < /dev/null & echo $! > ~/.omlx-window/pid; sleep 1", key + "\n")
    ssh("cat > ~/.omlx-window/guard.sh", GUARD)
    ssh("nohup bash ~/.omlx-window/guard.sh $(cat ~/.omlx-window/pid) >/dev/null 2>&1 < /dev/null & sleep 0.2")
    base = f"http://{IP}:{PORT}"
    for _ in range(60):
        try:
            if s["model"] in json.dumps(ask(base, key, None, "/v1/models")): return base
        except Exception: pass
        time.sleep(3)
    raise RuntimeError(f"{s['id']} did not come up; log on the Studio: ~/Library/Logs/AutomationHub/omlx-window-{s['id']}.log")


def gate(base, key, s):
    """It answers, and a tool call comes back as structured data. A model that fails this is not measured."""
    tool = {"type": "function", "function": {"name": "read_file", "description": "Read a file", "parameters": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]}}}
    t = time.time()
    r = ask(base, key, {"model": s["model"], "max_tokens": 2000, "reasoning_effort": s["bench_effort"], "tools": [tool],
                        "messages": [{"role": "user", "content": "Use the tool to read the file notes/today.md."}]})
    calls = r["choices"][0]["message"].get("tool_calls") or []
    ok = bool(calls) and json.loads(calls[0]["function"]["arguments"]).get("path") == "notes/today.md"
    log("gate", setup=s["id"], ok=ok, secs=round(time.time() - t, 1), wired_gib=ssh(WIRED))
    if not ok: raise RuntimeError(f"{s['id']} did not return a structured tool call")


def run(cmd, env, name):
    log("step_start", step=name); t = time.time()
    r = subprocess.run(cmd, env=env, cwd=os.path.join(HERE, ".."), capture_output=True, text=True)
    for line in r.stdout.splitlines():
        if line.startswith(("SUMMARY", "COMPARE")): print(line, flush=True)
    log("step_done", step=name, code=r.returncode, secs=round(time.time() - t), **({"tail": r.stderr.strip()[-300:]} if r.returncode else {}))
    return r


def measure(base, key, s, a):
    env = {**os.environ, "BENCH_API_KEY": key, "BENCH_LABEL": s["id"], "BENCH_EXTRA": json.dumps({"reasoning_effort": s["bench_effort"]}), "LMS_URL": base}
    run(["scripts/compare-setup.sh", base, s["model"], s["id"], a.long], env, "speed")
    out = subprocess.run(["bash", "-c", f". scripts/run-dir.sh; tuning_run_dir {shlex.quote(s['id'] + '-extract')}"], cwd=os.path.join(HERE, ".."), capture_output=True, text=True, check=True).stdout.strip()
    for p in ("kg-extract", "kg-extract-2", "kg-extract-3", "kg-extract-4"):
        run(["scripts/bench.sh", s["model"], "3", f"prompts/{p}.md", "8192"], {**env, "BENCH_OUT": out, "BENCH_NOCACHE": "1"}, p)
    run(["scripts/score-extraction.py", "--log", *[os.path.join(out, f) for f in sorted(os.listdir(out)) if f.endswith(".json")]], env, "score")
    for effort in s["task_efforts"]:
        for _ in range(a.runs):
            for task in ("hard-gitignore", "hard-cron", "hard-stock"):
                e = {**env, "REALTASK": task, "BENCH_LABEL": f"{s['id']}-{'thinking-off' if effort == 'none' else effort}"}
                if effort == "none":      # only the router can turn thinking off; every tier goes to this one model
                    route = f"{s['server']},{s['model']}"
                    e.update({f"ANTHROPIC_DEFAULT_{x}_MODEL": route for x in ("OPUS", "SONNET", "HAIKU", "FABLE")}, ANTHROPIC_SMALL_FAST_MODEL=route)
                    run(["scripts/real-task.sh", "studio", route], e, f"{task} thinking off")
                else:
                    run(["scripts/real-task.sh", "direct", s["model"], base], {**e, "BENCH_EFFORT": effort}, f"{task} {effort}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("window"); ap.add_argument("--long"); ap.add_argument("--only", nargs="+"); ap.add_argument("--runs", type=int, default=1, help="1 to screen, 3 to decide"); ap.add_argument("--plan", action="store_true")
    a = ap.parse_args()
    conf = json.load(open(a.window)); setups = [s for s in conf["setups"] if not a.only or s["id"] in a.only]
    if not setups: sys.exit("ev=error msg=\"--only names no setup in this file\"")
    bad = preflight(conf, setups)
    for b in bad: log("not_ready", msg=b)
    if a.plan or bad:
        print("setups:", ", ".join(s["id"] for s in setups)); return 1 if bad else 0
    if not a.long or not os.path.exists(a.long): sys.exit("ev=error msg=\"--long needs the prompt from make-long-context.sh\"")
    a.long = os.path.abspath(a.long)
    signal.signal(signal.SIGTERM, lambda *x: sys.exit(143))
    failed = []
    try:
        pause(); wait_quiet()
        for s in [x for x in setups if x["server"] == "lmstudio"]:
            base = f"http://{IP}:1234"; gate(base, "", s); measure(base, "", s, a)
        rest = [x for x in setups if x["server"] == "omlx"]
        if rest:
            ssh(f"{LMS} unload --all; {LMS} server stop"); time.sleep(5)
            log("lmstudio_out", wired_gib=ssh(WIRED)); key = router_key("omlx")
        for s in rest:
            try:
                log("setup_start", setup=s["id"]); base = serve(conf, s, key); gate(base, key, s); measure(base, key, s, a)
            except Exception as e:
                failed.append(s["id"]); log("setup_failed", setup=s["id"], msg=e)
            finally:
                stop_omlx(); time.sleep(5); log("setup_end", setup=s["id"], wired_gib=ssh(WIRED))
    finally:
        restore()
    log("window_done", failed=",".join(failed) or "none")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
