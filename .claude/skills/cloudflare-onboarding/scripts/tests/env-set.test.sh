#!/usr/bin/env bash
# env-set.test.sh - saving a value: it lands in .env, the committed copy holds
# only ciphertext, the value never reaches the terminal, and a "new machine"
# (no .env, only the committed copy and the key) gets the same value back.
#
# Needs the pinned dotenvx through npx (Node 20+ on PATH). Made-up values only.
# Run: bash scripts/tests/env-set.test.sh
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

SET="$SKILL_SCRIPTS/env-set.sh"
SYNC="$SKILL_SCRIPTS/env-sync.sh"
VALUE='made-up-token-value-7Qx'
TRICKY='made-up with spaces $HOME "quotes" and a # mark'

echo "env-set:"

d=$(sandbox)
( cd "$d" && printf '%s\n' "$VALUE" | bash "$SET" CLOUDFLARE_API_TOKEN ) >"$d/out" 2>"$d/err"
rc=$?
[ "$rc" -eq 0 ] && ok "saving a value from a pipe works" || bad "env-set failed (rc=$rc): $(cat "$d/err")"

grep -q "^CLOUDFLARE_API_TOKEN=" "$d/.env" 2>/dev/null \
  && ok "the value lands in the plaintext .env" || bad ".env has no CLOUDFLARE_API_TOKEN line"
grep -qE "^CLOUDFLARE_API_TOKEN=[\"']?encrypted:" "$d/.env.encrypted" 2>/dev/null \
  && ok "the committed copy holds ciphertext" || bad ".env.encrypted does not hold an encrypted value"
grep -qF "$VALUE" "$d/.env.encrypted" \
  && bad "THE VALUE IS IN THE COMMITTED COPY IN THE CLEAR" || ok "the value is not in the committed copy"
cat "$d/out" "$d/err" | grep -qF "$VALUE" \
  && bad "THE VALUE WAS PRINTED" || ok "the value never reaches the terminal"
[ -f "$d/.env.keys" ] && ok "a private key file was made" || bad "no .env.keys"
[ "$(stat -f %Lp "$d/.env")" = "600" ] && ok ".env is readable by its owner only" \
  || bad ".env mode is $(stat -f %Lp "$d/.env"), not 600"

# A second key, and an update of the first: no duplicate lines.
( cd "$d" && printf '%s\n' "$TRICKY" | bash "$SET" CLOUDFLARE_ACCOUNT_NOTE ) >/dev/null 2>&1
( cd "$d" && printf '%s\n' "$VALUE-2" | bash "$SET" CLOUDFLARE_API_TOKEN ) >/dev/null 2>&1
[ "$(grep -c '^CLOUDFLARE_API_TOKEN=' "$d/.env")" = "1" ] \
  && ok "updating a key replaces its line" || bad "updating a key duplicated its line"

# New machine: only the committed copy and the key.
rm "$d/.env"
( cd "$d" && bash "$SYNC" bootstrap ) >"$d/out" 2>"$d/err"
rc=$?
[ "$rc" -eq 0 ] && ok "bootstrap rebuilds .env" || bad "bootstrap failed (rc=$rc): $(cat "$d/err")"
got=$(cd "$d" && python3 - <<'PY'
import re
for line in open('.env'):
    m = re.match(r'^CLOUDFLARE_ACCOUNT_NOTE=(.*)$', line.rstrip('\n'))
    if m:
        v = m.group(1)
        if len(v) >= 2 and v[0] == v[-1] and v[0] in "'\"":
            v = v[1:-1]
        print(v)
PY
)
[ "$got" = "$TRICKY" ] && ok "a value with spaces, \$, quotes and # comes back exactly" \
  || bad "the tricky value came back changed"
cat "$d/out" "$d/err" | grep -qF "made-up" \
  && bad "bootstrap printed a value" || ok "bootstrap prints no value"

# Refuses to run with no name, or a bad name.
( cd "$d" && printf 'x\n' | bash "$SET" ) >/dev/null 2>&1; rc=$?
[ "$rc" -ne 0 ] && ok "no name is refused" || bad "env-set ran with no name"
( cd "$d" && printf 'x\n' | bash "$SET" 'bad name' ) >/dev/null 2>&1; rc=$?
[ "$rc" -ne 0 ] && ok "a bad name is refused" || bad "env-set accepted 'bad name'"
( cd "$d" && printf '\n' | bash "$SET" EMPTY_ONE ) >/dev/null 2>&1; rc=$?
[ "$rc" -ne 0 ] && ok "an empty value is refused" || bad "env-set saved an empty value"

# Node too old (bare node on this Mac is v18): refuse BEFORE writing .env, so a
# save is never left half done, plain in .env but missing from the committed copy
# (seen for real in hifth, 2026-11-11).
d=$(sandbox); mkdir -p "$d/bin"
printf '#!/usr/bin/env bash\n[ "${1:-}" = -v ] && echo v18.19.0 && exit 0\nexit 1\n' >"$d/bin/node"; chmod +x "$d/bin/node"
( cd "$d" && printf '%s\n' "$VALUE" | PATH="$d/bin:$PATH" bash "$SET" CLOUDFLARE_API_TOKEN ) >"$d/out" 2>"$d/err"; rc=$?
[ "$rc" -ne 0 ] && grep -q 'too old' "$d/err" && ok "an old Node is refused with what to do" || bad "old Node not refused (rc=$rc): $(cat "$d/err")"
[ ! -f "$d/.env" ] && ok "and nothing was written to .env" || bad "env-set wrote .env before finding Node too old"

finish
