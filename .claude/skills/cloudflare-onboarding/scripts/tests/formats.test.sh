#!/usr/bin/env bash
# formats.test.sh - the hidden-prompt save says what shape a value should be
# before asking, refuses a value of the wrong shape without saving or printing
# it, refuses to run when only the encrypted copy is here, and make env-check
# finds a saved value of the wrong shape by name only. A repo's own
# formats_local.py pins a region and adds shapes.
#
# Every address is made up; the password is a marker, so a test can check the
# refusal never repeats it. Run: bash scripts/tests/formats.test.sh
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

ENVFILE="$SKILL_SCRIPTS/lib/envfile.py"
SET="$SKILL_SCRIPTS/env-set.sh"
PASS='Marker-Pass-123'
REF='abcdefghijklmnopqrst'   # made up, 20 letters like a real one
GOOD="postgresql://postgres.$REF:$PASS@aws-0-us-east-1.pooler.supabase.com:5432/postgres"

# A copy of lib/ in a sandbox, so a formats_local.py there never touches the skill.
libcopy() {
  local d; d=$(mktemp -d "$SANDBOX_ROOT/lib.XXXXXX")
  cp "$SKILL_SCRIPTS/lib/envfile.py" "$SKILL_SCRIPTS/lib/formats.py" "$d/"
  printf '%s' "$d"
}

echo "formats:"

out=$(python3 "$ENVFILE" hint SUPABASE_DB_URL)
echo "$out" | grep -q 'postgresql://postgres\.<project ref>:<password>@' && echo "$out" | grep -qi 'session pooler' \
  && ok "it shows the database address's shape before asking" || bad "no shape shown: $out"
[ -z "$(python3 "$ENVFILE" hint SOME_OTHER_SECRET)" ] \
  && ok "a name with no shape on file shows nothing" || bad "a name with no shape printed a hint"

d=$(sandbox)
printf '%s\n' "$GOOD" | python3 "$ENVFILE" set SUPABASE_DB_URL "$d/.env" 2>"$d/err"
[ $? -eq 0 ] && [ "$(cat "$d/.env")" = "SUPABASE_DB_URL='$GOOD'" ] \
  && ok "an address of the right shape is saved" || bad "the right shape was not saved: $(cat "$d/err")"

# what | value | words the refusal must say
while IFS='|' read -r what value says; do
  d=$(sandbox)
  printf '%s\n' "$value" | python3 "$ENVFILE" set SUPABASE_DB_URL "$d/.env" >"$d/out" 2>"$d/err"
  rc=$?
  if [ $rc -eq 1 ] && grep -q -- "$says" "$d/err" && grep -q 'nothing saved' "$d/err" \
     && [ ! -e "$d/.env" ] && ! grep -qF "$PASS" "$d/out" "$d/err"; then
    ok "refused, nothing saved, password not shown: $what"
  else
    bad "not refused as expected (rc=$rc): $what"
  fi
done <<EOF
the dashboard's password placeholder left in|${GOOD/$PASS/[YOUR-PASSWORD]}|placeholder
the direct address, which needs IPv6|postgresql://postgres:$PASS@db.$REF.supabase.co:5432/postgres|direct address
the transaction pooler's port|${GOOD/:5432\//:6543/}|6543
the pooler with a plain user name|${GOOD/postgres.$REF/postgres}|postgres\.<project ref>
something that is not a database address|https://$REF.supabase.co|postgresql://
a password with an @ not written as %40|${GOOD/$PASS/$PASS@x}|%40
a password with a # not written as %23|${GOOD/$PASS/$PASS#x}|%23
encryption turned off|$GOOD?sslmode=disable|unencrypted
a space pasted in|${GOOD/:5432/ :5432}|space
EOF

# With no formats_local.py, any region's pooler is fine.
d=$(sandbox)
printf '%s\n' "${GOOD/us-east-1/us-west-2}" | python3 "$ENVFILE" set SUPABASE_DB_URL "$d/.env" 2>/dev/null \
  && ok "with no region pinned, another region is saved" || bad "another region was refused with no region pinned"

# A repo's formats_local.py pins the region and adds a shape of its own.
lib=$(libcopy)
cat >"$lib/formats_local.py" <<'PY'
STORE_REGION = 'us-east-1'
FORMATS = {'MADE_UP_KEY': {'hint': ['Expected: mk_ then 8 letters'],
                           'check': lambda v: [] if v.startswith('mk_') else ['it should start with mk_']}}
PY
d=$(sandbox)
printf '%s\n' "${GOOD/us-east-1/us-west-2}" | python3 "$lib/envfile.py" set SUPABASE_DB_URL "$d/.env" 2>"$d/err"
[ $? -eq 1 ] && grep -q 'us-east-1' "$d/err" && [ ! -e "$d/.env" ] \
  && ok "a pinned region refuses another region's pooler" || bad "a pinned region did not refuse another region"
python3 "$lib/envfile.py" hint SUPABASE_DB_URL | grep -q 'aws-0-us-east-1\.' \
  && ok "the hint names the pinned region" || bad "the hint does not name the pinned region"
printf 'nope\n' | python3 "$lib/envfile.py" set MADE_UP_KEY "$d/.env2" 2>"$d/err"
[ $? -eq 1 ] && grep -q 'mk_' "$d/err" \
  && ok "a repo's own shape is checked too" || bad "the repo's own shape was not checked"

# A repo's own database logins: each address is checked like the owner's, under its own user.
lib=$(libcopy)
cat >"$lib/formats_local.py" <<'PY'
STORE_REGION = 'us-east-1'
SUPABASE_LOGINS = {'MADE_UP_READER_URL': 'made_up_reader'}
PY
READER="${GOOD/postgres.$REF/made_up_reader.$REF}"
d=$(sandbox)
python3 "$lib/envfile.py" hint MADE_UP_READER_URL | grep -q 'postgresql://made_up_reader\.<project ref>:<password>@aws-0-us-east-1\.' \
  && ok "a login's hint names its own user" || bad "a login's hint does not name its own user"
printf '%s\n' "$READER" | python3 "$lib/envfile.py" set MADE_UP_READER_URL "$d/.env" 2>/dev/null \
  && ok "a login's own address is saved" || bad "a login's own address was refused"
printf '%s\n' "$GOOD" | python3 "$lib/envfile.py" set MADE_UP_READER_URL "$d/.env2" 2>"$d/err"
[ $? -eq 1 ] && grep -q 'made_up_reader\.<project ref>' "$d/err" && ! grep -qF "$PASS" "$d/err" && [ ! -e "$d/.env2" ] \
  && ok "the owner's address is refused where a login's belongs" || bad "the owner's address was saved as a login's"
printf '%s\n' "$READER" | python3 "$lib/envfile.py" set SUPABASE_DB_URL "$d/.env3" 2>/dev/null
[ $? -eq 1 ] && [ ! -e "$d/.env3" ] \
  && ok "a login's address is refused where the owner's belongs" || bad "a login's address was saved as the owner's"

[ ! -e "$lib/__pycache__" ] && ok "no __pycache__ folder is left beside the scripts" \
  || bad "a __pycache__ folder was left beside the scripts"

# The settings check: a wrong shape found by name only, never printing the value.
d=$(sandbox)
printf "CLOUDFLARE_ACCOUNT_ID='made-up'\nSUPABASE_DB_URL='https://%s.supabase.co'\n" "$REF" >"$d/.env"
python3 "$ENVFILE" shapes "$d/.env" >"$d/out" 2>"$d/err"
[ $? -eq 1 ] && grep -q 'SUPABASE_DB_URL is not the expected shape' "$d/err" && ! grep -qF "$REF" "$d/out" "$d/err" \
  && ok "the settings check finds a wrong shape by name only" || bad "the settings check missed it or printed the value"
printf "SUPABASE_DB_URL='%s'\n" "$GOOD" >"$d/.env"
python3 "$ENVFILE" shapes "$d/.env" >"$d/out" 2>"$d/err"
[ $? -eq 0 ] && ! grep -qF "$PASS" "$d/out" "$d/err" \
  && ok "the settings check passes a right shape, silently about its value" || bad "the settings check failed a right shape"
grep -q 'envfile.py shapes .env' "$SKILL_SCRIPTS/../templates/env.mk" \
  && ok "make env-check runs the settings check" || bad "env.mk's env-check does not run the shape check"
grep -q 'lib/formats.py' "$SKILL_SCRIPTS/install.sh" \
  && ok "the installer copies the shape list" || bad "install.sh does not copy lib/formats.py"

# Only the encrypted copy here: saving would rebuild it from one value. Refuse first.
d=$(sandbox)
printf 'CLOUDFLARE_API_TOKEN=encrypted:made-up\n' >"$d/.env.encrypted"
( cd "$d" && printf '%s\n' "$GOOD" | bash "$SET" SUPABASE_DB_URL ) >"$d/out" 2>"$d/err"
[ $? -eq 1 ] && grep -q 'make env-keys-pull' "$d/err" && grep -q 'make env-bootstrap' "$d/err" \
  && [ ! -e "$d/.env" ] && [ "$(cat "$d/.env.encrypted")" = "CLOUDFLARE_API_TOKEN=encrypted:made-up" ] \
  && ok "with only the encrypted copy here, saving refuses and names what to run" \
  || bad "saving ran with only the encrypted copy here: $(cat "$d/err")"

# A drift names both fixes, because either side may be the stale one.
d=$(sandbox)
printf "CLOUDFLARE_API_TOKEN='made-up-old'\n" >"$d/.env"
DEC_ENV=$'CLOUDFLARE_API_TOKEN=\'made-up-new\'\nASC_KEY_ID=\'made-up\'\n' \
  python3 "$ENVFILE" compare "$d/.env" .env.encrypted >"$d/out" 2>"$d/err"
[ $? -eq 1 ] && grep -q 'make env-encrypt' "$d/err" && grep -q 'make env-bootstrap' "$d/err" \
  && ! grep -qF 'made-up-' "$d/out" "$d/err" \
  && ok "a drift names both fixes and no value" || bad "a drift did not name both fixes, or printed a value"

finish
