#!/usr/bin/env bash
# claude-local — start Claude Code on a local model on the Studio, through the router.
#
#   claude-local [claude args…]                  the decided setup (current-setup.json names it)
#   claude-local --setup qwen-4 [claude args…]   a named setup from ../setups/<name>.json
#   claude-local [--setup NAME] --check          check only; says whether launching would swap
#
# Shell functions: claude-local, claude-local-qwen-3-6, claude-local-qwen-4
# (workspace functions-tools/claude-local.sh).
#
# Only one chat model is up on the Studio at a time (Qwen 3.6 and the 6-bit Qwen4 together need
# about 73 GB, past the 72 GB line). So when the named setup is not the one running, launching
# SWAPS the Studio over (decided by Omar, 2026-12-08):
#   to an omlx setup:     pause the keep-loaded job, unload LM Studio's chat models (the embedding
#                         model stays), start oMLX on the setup's port, wait for the model;
#   to a lmstudio setup:  stop oMLX, resume the keep-loaded job, wait for the model.
# A session already open on the other model breaks when it swaps. The router is never changed
# here: each setup's provider must already exist (the claude-studio-launch skill, "CCR config
# internals"); a mismatch stops with the fix.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$HERE/.."
DB="$HOME/.claude-code-router/config.sqlite"
LMS="'/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms'"
WARM="com.automationhub.lmstudio-warm"
log() { echo "$(date -u +%FT%TZ) pid=$$ ev=$1 ${*:2}" >&2; }
fail() {
  log error "msg=\"$1\""
  echo "claude-local: $1" >&2
  if [ -n "${2:-}" ]; then echo "  fix: $2" >&2; fi
  exit 2
}
jget() {  # jget <file> <dotted.key>
  python3 - "$1" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d.get(k) if isinstance(d, dict) else None
print("" if d is None else (json.dumps(d) if isinstance(d, (dict, list)) else d))
PY
}

NAME=""; CHECK_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --setup) NAME="${2:-}"; shift 2 ;;
    --check) CHECK_ONLY=1; shift ;;
    *) break ;;
  esac
done
DEFAULT=$(jget "$ROOT/current-setup.json" setup)
NAME="${NAME:-$DEFAULT}"
SETUP="${CLAUDE_LOCAL_SETUP:-$ROOT/setups/$NAME.json}"
[ -f "$SETUP" ] || fail "no setup named '$NAME' (looked for $SETUP)" "pick one of: $(ls "$ROOT/setups" | sed 's/\.json$//' | tr '\n' ' ')"
get() { jget "$SETUP" "$1"; }
HOST=$(get host); SERVER=$(get server); PORT=$(get port); MODEL=$(get model)
PROVIDER=$(get router.provider); EXTRA=$(get router.extra_body)
echo "claude-local: $NAME — $MODEL on $SERVER ($HOST:$PORT)$([ "$NAME" = "$DEFAULT" ] && echo ", the decided setup")" >&2

# 1. Node 22 for the router (it crashes under the default Node 18).
NODE22="$(ls -d "$HOME"/.nvm/versions/node/v22* 2>/dev/null | tail -1)/bin"
[ -x "$NODE22/node" ] || fail "Node 22 not found under ~/.nvm" "nvm install 22"
export PATH="$NODE22:$PATH"

# 2. The router must have this setup's provider, pointing at its port and model, thinking off.
[ -f "$DB" ] || fail "router config not found at $DB" "see the claude-studio-launch skill, 'CCR config internals'"
KEY=$(python3 - "$DB" "$PROVIDER" "$MODEL" "$PORT" "$EXTRA" <<'PY'
import json, sqlite3, sys
db, prov, model, port, extra = sys.argv[1:]
cfg = json.loads(sqlite3.connect(db).execute("select value_json from app_config where key='default'").fetchone()[0])
p = next((p for p in cfg.get("Providers", []) if p.get("name") == prov), None)
bad = []
if not p:
    bad.append(f"no router provider named {prov}")
else:
    if model not in (p.get("models") or []):
        bad.append(f"provider {prov} lists {p.get('models')}, not {model}")
    if f":{port}/" not in p.get("api_base_url", "") + "/":
        bad.append(f"provider {prov} does not use port {port}")
    got = (p.get("extraBody") or {}).get("default", {})
    for k, v in json.loads(extra or "{}").items():
        if got.get(k) != v:
            bad.append(f"provider {prov} sends {k}={got.get(k)!r}, want {v!r}")
for b in bad:
    print("claude-local: " + b, file=sys.stderr)
if bad:
    sys.exit(1)
print(p.get("api_key", ""))
PY
) || fail "the router does not match setups/$NAME.json (see the lines above)" "add or edit the provider as in the claude-studio-launch skill, 'CCR config internals', then restart the router"
log router_ok "provider=$PROVIDER model=$MODEL"

# 3. Is the Studio serving this setup's model now?
serving() {
  case "$SERVER" in
    lmstudio)
      ssh -o ConnectTimeout=5 "$HOST" "$LMS ps --json" 2>/dev/null | python3 -c '
import json, sys
try: print(" ".join(m.get("identifier") or m.get("modelKey", "") for m in json.load(sys.stdin)))
except Exception: print("")' ;;
    omlx)
      printf '%s\n' "$KEY" | ssh -o ConnectTimeout=5 "$HOST" "read -r K; curl -s -m 5 -H \"Authorization: Bearer \$K\" http://127.0.0.1:$PORT/v1/models" 2>/dev/null | python3 -c '
import json, sys
try: print(" ".join(m["id"] for m in json.load(sys.stdin).get("data", [])))
except Exception: print("")' ;;
    *) fail "unknown server '$SERVER' in $SETUP" "use lmstudio or omlx, or add it to this script" ;;
  esac
}
up() { case " $(serving) " in *" $MODEL "*) return 0 ;; *) return 1 ;; esac; }

swap_to_omlx() {
  local bin dir guard lg
  bin=$(get omlx.bin); dir=$(get omlx.model_dir); guard=$(get omlx.memory_guard_gb); lg=$(get omlx.log)
  log swap_start "to=omlx model=$MODEL note=\"pausing the keep-loaded job and unloading LM Studio's chat models\""
  printf '%s\n' "$KEY" | ssh "$HOST" "read -r K
    launchctl bootout gui/\$(id -u)/$WARM 2>/dev/null || true
    for m in \$($LMS ps --json | /usr/bin/python3 -c 'import json,sys; print(\" \".join(m[\"identifier\"] for m in json.load(sys.stdin) if m.get(\"type\",\"llm\")==\"llm\"))'); do $LMS unload \"\$m\" >/dev/null 2>&1 || true; done
    pgrep -f omlx-server >/dev/null || nohup $bin serve --model-dir $dir --host 0.0.0.0 --port $PORT --api-key \"\$K\" --memory-guard-gb $guard --headless >> $lg 2>&1 < /dev/null &
    sleep 1" || fail "could not swap $HOST to oMLX" "run the steps in the claude-studio-launch skill, 'Swapping models', by hand"
}
swap_to_lmstudio() {
  log swap_start "to=lmstudio model=$MODEL note=\"stopping oMLX and resuming the keep-loaded job\""
  ssh "$HOST" "pkill -f omlx-server 2>/dev/null || true
    for _ in \$(seq 1 20); do pgrep -f omlx-server >/dev/null || break; sleep 1; done
    launchctl bootstrap gui/\$(id -u) ~/Library/LaunchAgents/$WARM.plist 2>/dev/null || true
    launchctl kickstart gui/\$(id -u)/$WARM" || fail "could not swap $HOST back to LM Studio" "run the steps in the claude-studio-launch skill, 'Swapping models', by hand"
}

log server_check_start "host=$HOST server=$SERVER"
if up; then
  log server_ok "server=$SERVER model=$MODEL"
elif [ "$CHECK_ONLY" = 1 ]; then
  echo "claude-local: $MODEL is not up on $HOST; launching would swap the Studio to it (the other chat model is unloaded)" >&2
else
  case "$SERVER" in omlx) swap_to_omlx ;; lmstudio) swap_to_lmstudio ;; esac
  for _ in $(seq 1 60); do
    if up; then break; fi
    sleep 4
  done
  up || fail "$MODEL did not come up on $HOST within 4 minutes" "look at the server's log on $HOST ($([ "$SERVER" = omlx ] && get omlx.log || echo "~/Library/Logs/AutomationHub/lmstudio-warm.log"))"
  log swap_done "server=$SERVER model=$MODEL"
fi

# 4. The router's gateway must be up.
if ! curl -s -m 2 http://127.0.0.1:3457/health >/dev/null; then
  log ccr_start
  ccr start --no-open >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if curl -s -m 2 http://127.0.0.1:3457/health >/dev/null; then break; fi
    sleep 1
  done
  curl -s -m 2 http://127.0.0.1:3457/health >/dev/null || fail "the router's gateway did not start" "PATH=$NODE22:\$PATH ccr start --no-open, and read its output"
fi
log gateway_ok
if [ "$CHECK_ONLY" = 1 ]; then echo "claude-local: checked $SETUP" >&2; exit 0; fi

# 5. Launch. Every model tier Claude Code asks for (main, background, subagents) goes to this
#    setup's model, so nothing wakes the other one. Claude Code doesn't know a local model's
#    context size and assumes 1M tokens; tell it the context the setup loads, and it compacts below.
CTX=$(get load.context)
case "$CTX" in ''|*[!0-9]*) fail "load.context in $SETUP is '$CTX', not a number" "set load.context to the context the server loads, e.g. 131072" ;; esac
ROUTE="$PROVIDER,$MODEL"
for v in ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL ANTHROPIC_DEFAULT_HAIKU_MODEL ANTHROPIC_DEFAULT_FABLE_MODEL ANTHROPIC_SMALL_FAST_MODEL; do export "$v=$ROUTE"; done
log launch "setup=$NAME route=$ROUTE context=$CTX"
exec ccr default-claude-code cli -- --model "$ROUTE" --settings "{\"autoCompactWindow\": $CTX}" "$@"
