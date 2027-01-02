#!/usr/bin/env python3
"""test-window.py: run one A/B round on the Studio, start to finish, and put everything back.

  scripts/test-window.py windows/2027-01-02.json [--only ID ...] [--runs 1] [--long <long-prompt.md>]
  scripts/test-window.py windows/2027-01-02.json --plan     # checks only, changes nothing

For each setup in the file: serve it, check it answers and calls tools, measure speed
(compare-setup.sh), quality (the four extraction texts, scored and logged) and the three hard coding
tasks in Claude Code. Everything lands in records/bench-log.jsonl under the setup's id.

NEEDS OMAR'S GO FOR THIS WINDOW: it takes the local model offline and pauses jobs he runs.

While it runs the Studio has ONE model server. The kept models, LM Studio's API (so nothing can load a
model on demand), the keep-loaded job and the pull request tests are paused, and a guard on the
Studio stops the test server if wired memory passes GUARD_GIB (74). A keeper on the Studio restores
all of it at the end, also after an error, Ctrl-C, or 10 minutes without word from this Mac. The test server uses its own settings folder (~/.omlx-window).
"""
import argparse, glob, json, os, shlex, signal, sqlite3, subprocess, sys, tempfile, threading, time, urllib.request
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
HOST, PORT, IP = "mac-studio", 1235, os.environ.get("STUDIO_IP", "192.168.1.131")
GUARD_GIB, EMPTY_GIB, LOAD_MAX = 74, 20, 12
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
    if ssh("[ -e ~/.omlx-window/active ] && echo yes || true"): bad.append("an earlier window has not been restored (fix: see ~/.omlx-window/keeper.log on the Studio)")
    if int(ssh("df -g ~ | tail -1").split()[3]) < 40: bad.append("less than 40 GB free on the Studio")
    try: urllib.request.urlopen("http://127.0.0.1:3457/health", timeout=3)
    except Exception: bad.append("the router is not up (fix: ccr start --no-open under Node 22)")
    return bad


# Runs on the Studio for the whole window and does the restoring, so a closed laptop, a lost network or a second
# Ctrl-C can't leave the Studio half way. It starts when the "beat" file is removed or 10 minutes old, and tries
# again every minute until it works. LM Studio comes back only once the test server is gone: two at once has
# crashed this machine.
KEEPER = r"""cd ~/.omlx-window || exit 1
LMS="${LMS:-/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms}"; WAIT="${WAIT:-6}"; me=gui/$(id -u)
say() { echo "$(date -u +%FT%TZ) pid=$$ ev=$*" >> keeper.log; }
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }   # lms can hang
restore() {
  say restore_start
  p=$(cat pid 2>/dev/null)
  if [ -n "$p" ] && ps -o command= -p "$p" | grep -q omlx; then
    kill "$p"; for _ in $(seq 1 30); do kill -0 "$p" 2>/dev/null || break; sleep 1; done
    kill -9 "$p" 2>/dev/null; sleep 1
    if kill -0 "$p" 2>/dev/null; then say error msg=test_server_will_not_stop; return 1; fi
  fi
  if lsof -nP -ti tcp:PORT -sTCP:LISTEN >/dev/null; then say error msg=port_PORT_still_in_use; return 1; fi
  limit 60 "$LMS" server start --port 1234 --bind 0.0.0.0 >/dev/null 2>&1
  for j in $(cat jobs); do launchctl print "$me/$j" >/dev/null 2>&1 || launchctl bootstrap "$me" ~/Library/LaunchAgents/$j.plist; done
  for _ in $(seq 1 40); do
    up=$(limit 30 "$LMS" ps --json 2>/dev/null)
    case "$up" in *qwen3.6-35b-a3b-mtp*) case "$up" in *embedding*)
      for j in $(cat jobs); do launchctl print "$me/$j" >/dev/null 2>&1 || { say error msg=job_not_back job=$j; return 1; }; done; return 0 ;; esac ;; esac
    launchctl kickstart "$me/WARMJOB" 2>/dev/null; sleep "$WAIT"
  done
  say error msg=kept_models_not_loaded; return 1
}
while [ -e active ]; do
  if [ ! -e beat ] || [ $(( $(date +%s) - $(stat -f %m beat 2>/dev/null || echo 0) )) -gt 600 ]; then
    if restore; then rm -f active pid; say restore_ok; else sleep "$((WAIT * 10))"; fi
  fi
  sleep 2
done
""".replace("PORT", str(PORT)).replace("WARMJOB", JOBS[0])


class Beat(threading.Thread):
    """Tells the Studio every 30 s that this run is alive, and notices when the Studio already restored itself."""
    def __init__(self):
        super().__init__(daemon=True); self.stop, self.lost = threading.Event(), False

    def run(self):
        while not self.stop.wait(30):
            try: self.lost = "gone" in ssh("cd ~/.omlx-window && if [ -e active ]; then touch beat; else echo gone; fi", timeout=40)
            except Exception as e: log("beat_missed", msg=e)
            if self.lost: return


def pause():
    """Start the keeper first, then pause the jobs, and check that they are really gone."""
    ssh("mkdir -p ~/.omlx-window && cat > ~/.omlx-window/keeper.sh", KEEPER)
    ssh(f"cd ~/.omlx-window && rm -f pid && : > jobs && for j in {' '.join(JOBS)}; do launchctl print gui/$(id -u)/$j >/dev/null 2>&1 && echo $j >> jobs; done; touch beat active; "
        "nohup bash keeper.sh >/dev/null 2>&1 < /dev/null & echo $! > ~/.omlx-window/keeper.pid; sleep 0.2")
    log("pause", jobs=",".join(JOBS))
    left = ssh("; ".join(f"launchctl bootout gui/$(id -u)/{j} 2>/dev/null; sleep 1; launchctl print gui/$(id -u)/{j} >/dev/null 2>&1 && echo {j}" for j in JOBS) + "; true")
    if left: raise RuntimeError(f"could not pause {left}")


def assert_empty():
    """Nothing else may hold a model when oMLX starts: a second model server is what crashed this machine."""
    for _ in range(20):
        bad = ssh("; ".join(f"launchctl print gui/$(id -u)/{j} >/dev/null 2>&1 && echo '{j} is running'" for j in JOBS)
                  + f"; lsof -nP -ti tcp:1234 -sTCP:LISTEN >/dev/null && echo 'LM Studio still serves'; lsof -nP -ti tcp:{PORT} -sTCP:LISTEN >/dev/null && echo 'port {PORT} is in use'; true")
        wired = float(ssh(WIRED))
        if not bad and wired < EMPTY_GIB: return log("studio_empty", wired_gib=wired)
        time.sleep(3)
    raise RuntimeError(f"the Studio is not empty: {bad or ''} wired {wired} GiB (must be under {EMPTY_GIB})")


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


def restore(beat):
    """Ask the Studio's keeper to restore, and wait for it. True when everything is back."""
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP): signal.signal(sig, signal.SIG_IGN)
    beat.stop.set()
    if beat.is_alive(): beat.join(45)
    log("restore_start")
    for _ in range(90):
        try:
            if "done" in ssh("cd ~/.omlx-window && if [ ! -e active ]; then echo done; else rm -f beat; kill -0 $(cat keeper.pid) 2>/dev/null || "
                             "{ nohup bash keeper.sh >/dev/null 2>&1 < /dev/null & echo $! > keeper.pid; }; fi"):
                log("restore_ok", wired_gib=ssh(WIRED)); return True
        except Exception as e: log("restore_waiting", msg=e)
        time.sleep(10)
    log("restore_failed", fix="on the Studio read ~/.omlx-window/keeper.log; its keeper tries again every minute")
    return False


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


def check_up(base, key, s, beat):
    if beat.lost: raise RuntimeError("the Studio restored itself because this Mac was out of reach for 10 minutes")
    try: ok = s["model"] in json.dumps(ask(base, key, None, "/v1/models"))
    except Exception: ok = False
    if not ok: raise RuntimeError(f"the server for {s['id']} is gone; its memory guard may have stopped it (~/Library/Logs/AutomationHub/omlx-window-guard.log)")


def measure(base, key, s, a, beat):
    env = {**os.environ, "BENCH_API_KEY": key, "BENCH_LABEL": s["id"], "BENCH_EXTRA": json.dumps({"reasoning_effort": s["bench_effort"]}), "LMS_URL": base}

    def run(cmd, env, name):
        """One step. It counts only if it finished and the server still answers, so a dead server is never scored."""
        log("step_start", step=name); t = time.time()
        r = subprocess.run(cmd, env=env, cwd=os.path.join(HERE, ".."), capture_output=True, text=True)
        for line in r.stdout.splitlines():
            if line.startswith(("SUMMARY", "COMPARE")): print(line, flush=True)
        log("step_done", step=name, code=r.returncode, secs=round(time.time() - t))
        check_up(base, key, s, beat)
        if r.returncode: raise RuntimeError(f"{name} failed: {r.stderr.strip()[-300:]}")

    run(["scripts/compare-setup.sh", base, s["model"], s["id"], a.long], env, "speed")
    out = subprocess.run(["bash", "-c", f". scripts/run-dir.sh; tuning_run_dir {shlex.quote(s['id'] + '-extract')}"], cwd=os.path.join(HERE, ".."), capture_output=True, text=True, check=True).stdout.strip()
    for p in ("kg-extract", "kg-extract-2", "kg-extract-3", "kg-extract-4"):
        run(["scripts/bench.sh", s["model"], "3", f"prompts/{p}.md", "8192"], {**env, "BENCH_OUT": out, "BENCH_NOCACHE": "1"}, p)
    run(["scripts/score-extraction.py", "--log", *[os.path.join(out, f) for f in sorted(os.listdir(out)) if f.endswith(".json")]], env, "score")
    for effort in s["task_efforts"]:
        for _ in range(a.runs):
            for task in ("hard-gitignore", "hard-cron", "hard-stock"):
                with tempfile.NamedTemporaryFile("r", suffix=".jsonl") as part:
                    e = {**env, "REALTASK": task, "BENCH_LOG": part.name, "BENCH_LABEL": f"{s['id']}-{'thinking-off' if effort == 'none' else effort}"}
                    if effort == "none":      # only the router can turn thinking off
                        run(["scripts/real-task.sh", "studio", f"{s['server']},{s['model']}"], e, f"{task} thinking off")
                    else:
                        run(["scripts/real-task.sh", "direct", s["model"], base], {**e, "BENCH_EFFORT": effort}, f"{task} {effort}")
                    with open(os.path.join(HERE, "..", "records", "bench-log.jsonl"), "a") as f: f.write(part.read())


def selftest():
    """The keeper, run here against stand-ins for lms, launchctl and lsof: no Studio needed."""
    for busy in (False, True):
        with tempfile.TemporaryDirectory() as home:
            w, b = os.path.join(home, ".omlx-window"), os.path.join(home, "bin"); os.makedirs(w); os.makedirs(b)
            server = subprocess.Popen(["bash", "-c", "exec -a omlx-server sleep 60"]); time.sleep(0.3)
            for name, body in {"lms": f'echo "lms $1 server_alive=$(kill -0 {server.pid} 2>/dev/null && ps -o stat= -p {server.pid} | grep -qv Z && echo yes || echo no)" >> {home}/calls; [ "$1" = ps ] && echo qwen3.6-35b-a3b-mtp embedding',
                               "launchctl": f'echo "launchctl $1" >> {home}/calls; case "$1" in print) [ -e {home}/up ] ;; bootstrap) touch {home}/up ;; esac',
                               "lsof": "exit 0" if busy else "exit 1"}.items():
                with open(os.path.join(b, name), "w") as f: f.write("#!/bin/bash\n" + body + "\n")
                os.chmod(os.path.join(b, name), 0o755)
            for name, text in {"jobs": "\n".join(JOBS), "pid": str(server.pid), "active": "", "k.sh": KEEPER}.items():
                with open(os.path.join(w, name), "w") as f: f.write(text)
            threading.Thread(target=server.wait, daemon=True).start()
            k = subprocess.Popen(["bash", os.path.join(w, "k.sh")], env={**os.environ, "HOME": home, "PATH": b + ":" + os.environ["PATH"], "LMS": os.path.join(b, "lms"), "WAIT": "0"})
            time.sleep(6); k.kill(); k.wait()
            calls = open(os.path.join(home, "calls")).read() if os.path.exists(os.path.join(home, "calls")) else ""
            back = not os.path.exists(os.path.join(w, "active"))
            ok = (not back and "lms" not in calls) if busy else (back and "server_alive=no" in calls and "server_alive=yes" not in calls and "launchctl bootstrap" in calls)
            if server.poll() is None: server.kill()
            print("ok  " if ok else "FAIL", "test server still up: LM Studio stays down" if busy else "test server stops first, then LM Studio and the jobs come back")
            if not ok: print(calls); return 1
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("window", nargs="?"); ap.add_argument("--long"); ap.add_argument("--only", nargs="+"); ap.add_argument("--runs", type=int, default=1, help="1 to screen, 3 to decide"); ap.add_argument("--plan", action="store_true"); ap.add_argument("--test", action="store_true")
    a = ap.parse_args()
    if a.test: return selftest()
    if not a.window: ap.error("which window file?")
    conf = json.load(open(a.window)); setups = [s for s in conf["setups"] if not a.only or s["id"] in a.only]
    if not setups: sys.exit("ev=error msg=\"--only names no setup in this file\"")
    bad = preflight(conf, setups)
    for b in bad: log("not_ready", msg=b)
    if a.plan or bad:
        print("setups:", ", ".join(s["id"] for s in setups)); return 1 if bad else 0
    if not a.long:          # about 40,000 tokens of the hub's own docs, the same for every setup of the round
        a.long = os.path.join(tempfile.mkdtemp(), "long.md")
        subprocess.run([os.path.join(HERE, "make-long-context.sh"), a.long, "160000", *sorted(glob.glob(os.path.expanduser("~/Workspace/git/automation-hub/docs/*.md")))], check=True)
    a.long = os.path.abspath(a.long)
    subprocess.Popen(["caffeinate", "-i", "-s", "-w", str(os.getpid())])
    for sig in (signal.SIGTERM, signal.SIGHUP): signal.signal(sig, lambda *x: sys.exit(143))
    beat, back, paused = Beat(), True, False
    failed = []
    try:
        wait_quiet(); paused = True; beat.start(); pause()
        for s in [x for x in setups if x["server"] == "lmstudio"]:
            base = f"http://{IP}:1234"; gate(base, "", s); measure(base, "", s, a, beat)
        rest = [x for x in setups if x["server"] == "omlx"]
        if rest:
            ssh(f"[ -e ~/.omlx-window/active ] || {{ echo 'the Studio already restored itself' >&2; exit 1; }}; {LMS} unload --all; {LMS} server stop"); key = router_key("omlx")
        for s in rest:
            try:
                log("setup_start", setup=s["id"]); assert_empty(); base = serve(conf, s, key); gate(base, key, s); measure(base, key, s, a, beat)
            except Exception as e:
                failed.append(s["id"]); log("setup_failed", setup=s["id"], msg=e)
                if beat.lost: break
            finally:
                stop_omlx(); time.sleep(5); log("setup_end", setup=s["id"], wired_gib=ssh(WIRED))
    finally:
        if paused: back = restore(beat)
        else: log("nothing_changed", msg="stopped before the pause, so there is nothing to restore")
    log("window_done", failed=",".join(failed) or "none", studio_restored=back)
    return 0 if back and not failed else 1


if __name__ == "__main__":
    sys.exit(main())
