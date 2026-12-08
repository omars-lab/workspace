#!/usr/bin/env bash
# claude-local — start Claude Code on the local model, with the setup we last decided on.
#
#   claude-local [claude args…]     check the setup, then launch Claude Code through the router
#   claude-local --check            check only: print the setup and whether everything matches it
#
# The decided setup lives in ../current-setup.json (server, model, port, load flags, router
# extras). This script does not change the router or the Studio; it checks that both match the
# file and stops with the fix when they don't, so a session never runs on a stale or half-switched
# setup. Change the file only when an lmstudio-tuning decision lands (that skill, section 5).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETUP="${CLAUDE_LOCAL_SETUP:-$HERE/../current-setup.json}"
DB="$HOME/.claude-code-router/config.sqlite"
log() { echo "$(date -u +%FT%TZ) pid=$$ ev=$1 ${*:2}" >&2; }
fail() {
  log error "msg=\"$1\""
  echo "claude-local: $1" >&2
  if [ -n "${2:-}" ]; then echo "  fix: $2" >&2; fi
  exit 2
}

[ -f "$SETUP" ] || fail "no setup file at $SETUP"
get() {
  python3 - "$SETUP" "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d.get(k) if isinstance(d, dict) else None
print("" if d is None else (json.dumps(d) if isinstance(d, (dict, list)) else d))
PY
}
HOST=$(get host); SERVER=$(get server); PORT=$(get port); MODEL=$(get model)
PROVIDER=$(get router.provider); EXTRA=$(get router.extra_body); KEYENV=$(get api_key_env)
CHECK_ONLY=0
if [ "${1:-}" = "--check" ]; then CHECK_ONLY=1; shift; fi
echo "claude-local: $MODEL on $SERVER ($HOST:$PORT), decided $(get decided)" >&2

# 1. Node 22 for the router (it crashes under the default Node 18).
NODE22="$(ls -d "$HOME"/.nvm/versions/node/v22* 2>/dev/null | tail -1)/bin"
[ -x "$NODE22/node" ] || fail "Node 22 not found under ~/.nvm" "nvm install 22"
export PATH="$NODE22:$PATH"

# 2. The router's provider must point at the decided model and turn thinking off.
[ -f "$DB" ] || fail "router config not found at $DB" "see the claude-studio-launch skill, 'CCR config internals'"
if ! python3 - "$DB" "$PROVIDER" "$MODEL" "$PORT" "$EXTRA" <<'PY'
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
default = cfg.get("Router", {}).get("default")
if default != f"{prov},{model}":
    bad.append(f"router default is {default}, want {prov},{model}")
for b in bad:
    print("claude-local: " + b, file=sys.stderr)
sys.exit(1 if bad else 0)
PY
then
  fail "the router does not match current-setup.json (see the lines above)" "edit the router's provider as in the claude-studio-launch skill, 'CCR config internals', then restart the router"
fi
log router_ok "provider=$PROVIDER model=$MODEL"

# 3. The Studio must be serving the decided model on the decided server.
log server_check_start "host=$HOST server=$SERVER"
case "$SERVER" in
  lmstudio)
    LMS="'/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms'"
    loaded=$(ssh -o ConnectTimeout=5 -o BatchMode=yes "$HOST" "$LMS ps --json" 2>/dev/null | python3 -c '
import json, sys
try:
    print(" ".join(m.get("identifier", "") for m in json.load(sys.stdin) or []))
except Exception:
    print("")' || true)
    log server_check_done "loaded=\"$loaded\""
    [ -n "$loaded" ] || fail "could not read what LM Studio has loaded on $HOST" "check ssh $HOST and that LM Studio runs there; the warm job reloads it: launchctl kickstart gui/\$(id -u)/com.automationhub.lmstudio-warm"
    case " $loaded " in
      *" $MODEL "*) ;;
      *) fail "LM Studio on $HOST has [$loaded] loaded, not $MODEL" "restart the warm job on $HOST, or: lms load $MODEL -c $(get load.context) --parallel $(get load.parallel) --identifier $MODEL" ;;
    esac ;;
  omlx)
    if [ -z "$KEYENV" ] || [ -z "${!KEYENV:-}" ]; then
      fail "oMLX needs its API key in the variable named by api_key_env (${KEYENV:-unset})" "export it from your secrets before running claude-local"
    fi
    ids=$(ssh -o ConnectTimeout=5 -o BatchMode=yes "$HOST" "curl -s -m 5 -H 'Authorization: Bearer ${!KEYENV}' localhost:$PORT/v1/models" 2>/dev/null | python3 -c '
import json, sys
try:
    print(" ".join(m["id"] for m in json.load(sys.stdin)["data"]))
except Exception:
    print("")' || true)
    log server_check_done "models=\"$ids\""
    case " $ids " in
      *" $MODEL "*) ;;
      *) fail "oMLX on $HOST serves [$ids], not $MODEL" "start oMLX as in the lmstudio-tuning skill, section 6" ;;
    esac ;;
  *) fail "unknown server '$SERVER' in $SETUP" "use lmstudio or omlx, or add a check for the new server to this script" ;;
esac
log server_ok "server=$SERVER model=$MODEL"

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
if [ "$CHECK_ONLY" = 1 ]; then echo "claude-local: setup matches $SETUP" >&2; exit 0; fi
# 5. Claude Code doesn't know a local model's context size and assumes 1M tokens, so it would let
#    a conversation grow past what the server holds and the server would refuse it. Tell it the
#    context the setup loads; it keeps its own buffer below that and compacts there.
CTX=$(get load.context)
case "$CTX" in ''|*[!0-9]*) fail "load.context in $SETUP is '$CTX', not a number" "set load.context to the context the server loads, e.g. 131072" ;; esac
WINDOW=$CTX
log launch "model=$MODEL context=$CTX compact_window=$WINDOW"
exec ccr default-claude-code cli -- --model "$MODEL" --settings "{\"autoCompactWindow\": $WINDOW}" "$@"
