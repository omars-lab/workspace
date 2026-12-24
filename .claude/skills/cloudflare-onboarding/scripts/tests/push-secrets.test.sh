#!/usr/bin/env bash
# push-secrets.test.sh - copying secrets from .env to GitHub and Cloudflare Pages:
# by default it only reports what is where; --push sends each value on stdin
# (never on a command line, never printed); wrangler is run with the repo's own
# Cloudflare token and account, not whatever account the laptop is logged in to.
# Stand-in gh and wrangler log their command line, stdin and environment.
# Run: bash scripts/tests/push-secrets.test.sh
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

PUSH="$SKILL_SCRIPTS/push-secrets.py"

fake() {
  local bin="$1/bin"
  mkdir -p "$bin"
  cat >"$bin/gh" <<'SH'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >>"$FAKE_DIR/argv.log"
case "$1 $2" in
  "secret list") echo '[{"name":"ALREADY_THERE"}]' ;;
  "secret set")  printf '%s=%s\n' "$3" "$(cat)" >>"$FAKE_DIR/gh.stdin" ;;
esac
SH
  cat >"$bin/wrangler" <<'SH'
#!/usr/bin/env bash
printf 'wrangler %s\n' "$*" >>"$FAKE_DIR/argv.log"
printf 'token=%s account=%s\n' "${CLOUDFLARE_API_TOKEN:-none}" "${CLOUDFLARE_ACCOUNT_ID:-none}" >>"$FAKE_DIR/wrangler.env"
case "$1 $2 $3" in
  "pages secret list") printf 'The "production" environment of your Pages project "p" has access to the following secrets:\n  - ALREADY_THERE: Value Encrypted\n' ;;
  "pages secret put")  printf '%s=%s\n' "$4" "$(cat)" >>"$FAKE_DIR/wrangler.stdin" ;;
esac
SH
  chmod +x "$bin/gh" "$bin/wrangler"
}

run() { ( cd "$1" && FAKE_DIR="$1" PATH="$1/bin:$PATH" CLOUDFLARE_API_TOKEN=made-up-laptop-login python3 "$PUSH" "${@:2}" ) >"$1/out" 2>&1; echo $?; }

echo "push-secrets:"

d=$(sandbox); fake "$d"
printf "CLOUDFLARE_API_TOKEN='made-up-repo-token'\nCLOUDFLARE_ACCOUNT_ID=0000aaaa\nAPP_SECRET='made-up-app-secret'\nALREADY_THERE=made-up-old\n" >"$d/.env"

# 1 - default: report only.
rc=$(run "$d" --github owner/repo --pages p APP_SECRET ALREADY_THERE)
grep -q 'secret set\|secret put' "$d/argv.log" && bad "a plain run pushed something" || ok "a plain run pushes nothing"
grep -q 'APP_SECRET' "$d/out" && grep -qi 'not on GitHub\|missing' "$d/out" && ok "it says which are missing where" \
  || bad "no missing report: $(cat "$d/out")"
[ "$rc" -eq 1 ] && ok "and exits 1 while something is missing" || bad "exit $rc with a secret missing"

# 2 - --push: values go on stdin, the right ones, nowhere else.
rc=$(run "$d" --github owner/repo --pages p --push APP_SECRET)
[ "$rc" -eq 0 ] && ok "--push works" || bad "--push failed (rc=$rc): $(cat "$d/out")"
grep -qx 'APP_SECRET=made-up-app-secret' "$d/gh.stdin" && ok "GitHub got the value on stdin" || bad "gh stdin: $(cat "$d/gh.stdin" 2>&1)"
grep -qx 'APP_SECRET=made-up-app-secret' "$d/wrangler.stdin" && ok "Pages got the value on stdin" || bad "wrangler stdin: $(cat "$d/wrangler.stdin" 2>&1)"
grep -q 'made-up-' "$d/argv.log" && bad "A VALUE WAS ON A COMMAND LINE" || ok "no value on any command line"
grep -q 'made-up-' "$d/out" && bad "A VALUE WAS PRINTED" || ok "no value printed"
grep -q 'repo=owner/repo\|-R owner/repo\|--repo owner/repo' "$d/argv.log" && ok "gh was pointed at the named repo" || bad "gh repo not passed"

# 3 - wrangler uses the repo's own token and account, not the laptop's login.
! grep -q 'made-up-laptop-login' "$d/wrangler.env" && grep -q 'token=made-up-repo-token account=0000aaaa' "$d/wrangler.env" \
  && ok "wrangler ran with this repo's token and account" || bad "wrangler env: $(cat "$d/wrangler.env")"

# 4 - a name not in .env, or still encrypted, is refused before anything is sent.
printf "ENC_ONE='encrypted:BBxx'\n" >>"$d/.env"
: >"$d/argv.log"
rc=$(run "$d" --github owner/repo --push NOT_SAVED ENC_ONE)
[ "$rc" -ne 0 ] && ! grep -q 'secret set' "$d/argv.log" && ok "a missing or encrypted value stops the push before anything is sent" \
  || bad "it pushed with a bad name (rc=$rc): $(cat "$d/out")"

# 5 - nowhere to push to.
rc=$(run "$d" APP_SECRET)
[ "$rc" -eq 2 ] && ok "no --github or --pages is a usage error" || bad "no target: rc=$rc"

finish
