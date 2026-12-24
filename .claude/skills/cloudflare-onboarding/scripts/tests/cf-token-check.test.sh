#!/usr/bin/env bash
# cf-token-check.test.sh - the token check says works / ends soon / refused,
# tries both places Cloudflare checks a token (user profile, then account),
# and never shows a token: not in its output, not on any command line.
#
# A stand-in `curl` on PATH answers the way Cloudflare's verify call does. It
# logs its command line so the test can prove the token was never in it.
# Run: bash scripts/tests/cf-token-check.test.sh
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

CHECK="$SKILL_SCRIPTS/cf-token-check.py"

fake_bin() {
  local bin="$1/bin"
  mkdir -p "$bin"
  cat >"$bin/curl" <<'SH'
#!/usr/bin/env bash
# Stand-in for curl. Reads the Authorization header from stdin (-H @-).
printf '%s\n' "$*" >>"$FAKE_LOG"
header=$(cat)
token=${header#Authorization: Bearer }
url="${@: -1}"
FAKE_TOKEN="$token" FAKE_URL="$url" python3 - <<'PY'
import os, json, datetime
tok, url = os.environ["FAKE_TOKEN"].strip(), os.environ["FAKE_URL"]
now = datetime.datetime.now(datetime.timezone.utc)
def ok(days=None):
    r = {"id": "abcdef123456", "status": "active"}
    if days is not None:
        r["expires_on"] = (now + datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")
    return {"success": True, "errors": [], "result": r}
refused = {"success": False, "errors": [{"code": 1000, "message": "Invalid API Token"}], "result": None}
user = "/user/tokens/verify" in url
if tok == "made-up-good":
    out = ok(100) if user else refused
elif tok == "made-up-soon":
    out = ok(5) if user else refused
elif tok == "made-up-forever":
    out = ok() if user else refused
elif tok == "made-up-account":
    out = refused if user else ok(200)
else:
    out = refused
print(json.dumps(out))
PY
SH
  chmod +x "$bin/curl"
  printf '%s' "$bin"
}

run() { ( cd "$1" && FAKE_LOG="$1/argv.log" PATH="$2:$PATH" python3 "$CHECK" "${@:3}" ) >"$1/out" 2>"$1/err"; echo $?; }
never_shown() {
  if cat "$1/out" "$1/err" "$1/argv.log" 2>/dev/null | grep -q 'made-up-'; then
    bad "A TOKEN WAS SHOWN ($2)"
  else
    ok "no token in output or on a command line ($2)"
  fi
}

echo "cf-token-check:"

# 1 - a working token with an end date far off.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-good\nCLOUDFLARE_ACCOUNT_ID=0000aaaa\n' >"$d/.env"
rc=$(run "$d" "$bin")
[ "$rc" -eq 0 ] && ok "a working token passes" || bad "a working token failed (rc=$rc): $(cat "$d/out" "$d/err")"
grep -q 'CLOUDFLARE_API_TOKEN.*works' "$d/out" && ok "it says the token works, by name" || bad "no 'works' line: $(cat "$d/out")"
grep -q 'user profile' "$d/out" && ok "it says where the token was made" || bad "it does not say user profile vs account"
never_shown "$d" "working token"

# 2 - a token made under the account: the user check refuses, the account check passes.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-account\nCLOUDFLARE_ACCOUNT_ID=0000aaaa\n' >"$d/.env"
rc=$(run "$d" "$bin")
[ "$rc" -eq 0 ] && ok "an account-made token passes" || bad "an account-made token failed: $(cat "$d/out")"
grep -q 'account' "$d/out" && ok "and it says it was made under the account" || bad "it does not say account"
grep -q '/accounts/0000aaaa/tokens/verify' "$d/argv.log" && ok "it asked the account's own check" || bad "the account check was never called"
never_shown "$d" "account token"

# 3 - ends soon: still works, but the check fails so it gets renewed.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-soon\n' >"$d/.env"
rc=$(run "$d" "$bin")
[ "$rc" -ne 0 ] && ok "a token ending in 5 days fails the check" || bad "a token ending in 5 days passed"
grep -qi 'ends in 5 day\|ends in 4 day' "$d/out" && ok "it says how many days are left" || bad "no days-left line: $(cat "$d/out")"

# 4 - refused.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_DNS_TOKEN=made-up-revoked\nCLOUDFLARE_ACCOUNT_ID=0000aaaa\n' >"$d/.env"
rc=$(run "$d" "$bin")
[ "$rc" -ne 0 ] && ok "a refused token fails" || bad "a refused token passed"
grep -q 'CLOUDFLARE_DNS_TOKEN.*refused' "$d/out" && ok "it names the refused token" || bad "no refused line: $(cat "$d/out")"
never_shown "$d" "refused token"

# 5 - no end date is fine, and said.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-forever\n' >"$d/.env"
rc=$(run "$d" "$bin")
[ "$rc" -eq 0 ] && ok "a token with no end date passes" || bad "no-end-date token failed"
grep -q 'no end date' "$d/out" && ok "and it says it has no end date" || bad "it does not say 'no end date'"

# 6 - session start: silent when all is well...
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-good\n' >"$d/.env"
rc=$(run "$d" "$bin" --session-start)
[ "$rc" -eq 0 ] && [ ! -s "$d/out" ] && ok "session start prints nothing when all is well" \
  || bad "session start printed when all was well: $(cat "$d/out")"

# 7 - ...asks the owner when a token is ending...
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-soon\n' >"$d/.env"
rc=$(run "$d" "$bin" --session-start)
[ "$rc" -eq 0 ] && ok "session start never blocks the session" || bad "session start exited $rc"
grep -q 'AskUserQuestion' "$d/out" && ok "it tells the session to ask the owner" || bad "no ask instruction: $(cat "$d/out")"

# 8 - ...and says so when it could not run at all (never silent).
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-good\n' >"$d/.env"
rm "$bin/curl"; printf '#!/bin/sh\nexit 7\n' >"$bin/curl"; chmod +x "$bin/curl"
rc=$(run "$d" "$bin" --session-start)
grep -qi 'could not' "$d/out" && ok "a check that could not run says so" || bad "an unreachable check was silent"

# 9 - only the sidecar here: says how to rebuild .env, never reads ciphertext as a token.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'DOTENV_PUBLIC_KEY="02ab"\nCLOUDFLARE_API_TOKEN="encrypted:BBxx"\n' >"$d/.env.encrypted"
rc=$(run "$d" "$bin")
[ "$rc" -ne 0 ] && grep -q 'env-bootstrap' "$d/out" "$d/err" && ok "no .env: it says to run env-bootstrap" \
  || bad "no .env: wrong advice (rc=$rc): $(cat "$d/out" "$d/err")"
[ ! -s "$d/argv.log" ] && ok "and it sent nothing to Cloudflare" || bad "it sent ciphertext to Cloudflare"

# 10 - names given on the command line limit the check to those.
d=$(sandbox); bin=$(fake_bin "$d")
printf 'CLOUDFLARE_API_TOKEN=made-up-good\nCLOUDFLARE_DNS_TOKEN=made-up-revoked\n' >"$d/.env"
rc=$(run "$d" "$bin" CLOUDFLARE_API_TOKEN)
[ "$rc" -eq 0 ] && ! grep -q DNS_TOKEN "$d/out" && ok "a named token is the only one checked" \
  || bad "naming one token still checked others"

# 11 - session start with no token saved yet says so (a silent check looks like a passing one).
d=$(sandbox); bin=$(fake_bin "$d")
printf 'OTHER=made-up-x\n' >"$d/.env"
rc=$(run "$d" "$bin" --session-start)
[ "$rc" -eq 0 ] && grep -q 'no Cloudflare token saved yet' "$d/out" && grep -q 'AskUserQuestion' "$d/out" \
  && ok "session start with no token says so and asks" || bad "no-token session start (rc=$rc): $(cat "$d/out")"

finish
