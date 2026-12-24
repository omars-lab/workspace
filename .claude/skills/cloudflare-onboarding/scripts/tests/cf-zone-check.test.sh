#!/usr/bin/env bash
# cf-zone-check.test.sh - the domain check reads the registry, the resolvers and
# Cloudflare, gives the right next step for each stage of a move, and never shows
# the token. Stand-in curl and dig answer from files the test writes.
# Run: bash scripts/tests/cf-zone-check.test.sh
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

CHECK="$SKILL_SCRIPTS/cf-zone-check.py"

# fake <dir> <registry ns> <resolver ns> <cf status> <cf ns> [<registry's own servers' ns>]
#   ("-" for cf status = not added). The last one is what the .app registry's own
#   nameservers answer when asked directly; it defaults to <registry ns>, and
#   "none" means they give no answer (so the check falls back to RDAP).
fake() {
  local d="$1" bin="$1/bin"
  mkdir -p "$bin"
  printf '%s' "$2" >"$d/reg"; printf '%s' "$3" >"$d/res"; printf '%s' "$4" >"$d/cfstatus"; printf '%s' "$5" >"$d/cfns"
  printf '%s' "${6:-$2}" >"$d/tldns"
  printf '%s' "${7:-yes}" >"$d/dnsok"   # can the token read the domain's DNS records?
  : >"$d/argv.log"   # exists even when curl is never called, so "never called" is a real check
  cat >"$bin/curl" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_DIR/argv.log"
cat >/dev/null
url="${@: -1}"
FAKE_URL="$url" python3 - <<'PY'
import os, json
d, url = os.environ["FAKE_DIR"], os.environ["FAKE_URL"]
r = lambda n: open(os.path.join(d, n)).read().split()
if "rdap.org" in url:
    print(json.dumps({"nameservers": [{"ldhName": n.upper()} for n in r("reg")]}))
elif "/dns_records" in url:
    if open(os.path.join(d, "dnsok")).read() == "yes":
        print(json.dumps({"success": True, "errors": [], "result": [{"type": "A"}, {"type": "MX"}]}))
    else:
        print(json.dumps({"success": False, "errors": [{"code": 10000, "message": "Authentication error"}], "result": None}))
else:
    st = open(os.path.join(d, "cfstatus")).read()
    res = [] if st == "-" else [{"id": "zone1", "name": "example.app", "status": st, "name_servers": r("cfns")}]
    print(json.dumps({"success": True, "errors": [], "result": res}))
PY
SH
  cat >"$bin/dig" <<'SH'
#!/usr/bin/env bash
# Stand-in dig: "NS app" names the registry's server; "@server" asks it directly;
# anything else is an ordinary resolver.
printf '%s\n' "$*" >>"$FAKE_DIR/dig.log"
last="${@: -1}"
case "$last" in
  app) echo "ns-tld1.registry.test." ;;
  @*) tld=$(cat "$FAKE_DIR/tldns")
      [ "$tld" = none ] && exit 0
      for n in $tld; do printf 'example.app.\t10800\tIN\tNS\t%s.\n' "$n"; done ;;
  *) for n in $(cat "$FAKE_DIR/res"); do echo "$n."; done ;;
esac
SH
  chmod +x "$bin/curl" "$bin/dig"
}

run() { ( cd "$1" && FAKE_DIR="$1" PATH="$1/bin:$PATH" python3 "$CHECK" example.app ) >"$1/out" 2>&1; echo $?; }
OLD="dns1.registrar-servers.com dns2.registrar-servers.com"
CF="ada.ns.cloudflare.com bob.ns.cloudflare.com"

echo "cf-zone-check:"

# 1 - added to Cloudflare, nameservers not changed yet.
d=$(sandbox); fake "$d" "$OLD" "$OLD" pending "$CF"
printf 'CLOUDFLARE_API_TOKEN=made-up-zone-read\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 1 ] && grep -q 'change the nameservers' "$d/out" && grep -q 'ada.ns.cloudflare.com' "$d/out" \
  && ok "not moved yet: it says which two nameservers to enter" || bad "not moved yet (rc=$rc): $(cat "$d/out")"
grep -q 'zones?name=example.app' "$d/argv.log" && ok "it asked Cloudflare about this domain" || bad "Cloudflare was not asked"
cat "$d/out" "$d/argv.log" | grep -q 'made-up-' && bad "THE TOKEN WAS SHOWN" || ok "no token in output or on a command line"

# 2 - the registrar has them, Cloudflare still pending.
d=$(sandbox); fake "$d" "$CF" "$OLD" pending "$CF"
printf 'CLOUDFLARE_API_TOKEN=made-up-zone-read\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 1 ] && grep -q 'has not noticed yet' "$d/out" \
  && ok "changed but pending: it says to wait or ask Cloudflare to look again" || bad "pending (rc=$rc): $(cat "$d/out")"

# 3 - active, resolvers lagging.
d=$(sandbox); fake "$d" "$CF" "$OLD" active "$CF"
printf 'CLOUDFLARE_API_TOKEN=made-up-zone-read\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 0 ] && grep -q 'done' "$d/out" && grep -q 'clears by itself' "$d/out" \
  && ok "active: done, and the resolver lag is called normal" || bad "active (rc=$rc): $(cat "$d/out")"

# 4 - not added to the account.
d=$(sandbox); fake "$d" "$OLD" "$OLD" - ""
printf 'CLOUDFLARE_API_TOKEN=made-up-zone-read\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 1 ] && grep -q 'add the domain' "$d/out" && ok "not added: it says to add it first" || bad "not added: $(cat "$d/out")"

# 5 - no token: registry and resolvers still checked, Cloudflare skipped with a reason.
d=$(sandbox); fake "$d" "$OLD" "$OLD" pending "$CF"
rc=$(run "$d")
[ "$rc" -eq 1 ] && grep -q 'not checked' "$d/out" && grep -q 'dns1.registrar-servers.com' "$d/out" \
  && ok "no token: it still reads the registry and says why Cloudflare was skipped" || bad "no token: $(cat "$d/out")"
! grep -q 'cloudflare.com/client' "$d/argv.log" && ok "and it never called Cloudflare's API" || bad "it called the API with no token"

# 6 - the registry has switched, but RDAP still serves the old answer from its cache
#     (seen for real on hifth.app, 2026-11-11). The registry's own servers win.
d=$(sandbox); fake "$d" "$OLD" "$OLD" pending "$CF" "$CF"
rc=$(run "$d")
grep -q 'registry says .*ada.ns.cloudflare.com' "$d/out" && grep -q 'already points at Cloudflare' "$d/out" \
  && ok "the registry's own servers are believed over a stale RDAP cache" || bad "stale RDAP won: $(cat "$d/out")"
grep -q '@ns-tld1.registry.test' "$d/dig.log" && ok "it asked the registry's server directly" || bad "the registry's server was not asked"

# 7 - the registry's servers give no answer: it falls back to RDAP rather than saying nothing.
d=$(sandbox); fake "$d" "$CF" "$OLD" pending "$CF" none
rc=$(run "$d")
grep -q 'registry says .*ada.ns.cloudflare.com' "$d/out" \
  && ok "no answer from the registry's servers: it falls back to RDAP" || bad "no fallback: $(cat "$d/out")"

# 8 - only a read-only token is saved, under another name (as in hifth, 2026-11-11): it is used.
d=$(sandbox); fake "$d" "$CF" "$CF" active "$CF"
printf 'CLOUDFLARE_READ_TOKEN=made-up-read-all\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 0 ] && grep -q 'done' "$d/out" \
  && ok "any saved Cloudflare token is used when the usual names are missing" || bad "other token name ignored (rc=$rc): $(cat "$d/out")"

# 9 - active, and the token can read the DNS records: it says so, with the count.
d=$(sandbox); fake "$d" "$CF" "$CF" active "$CF"
printf 'CLOUDFLARE_API_TOKEN=made-up-zone-read\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 0 ] && grep -q 'DNS records .*2 readable' "$d/out" \
  && ok "it says the token can read the domain's DNS records" || bad "DNS records not reported (rc=$rc): $(cat "$d/out")"

# 10 - the token sees the domain but not its DNS records (hifth's first edit token,
#      2026-11-11, missing its DNS permission): not done; it says which permission.
d=$(sandbox); fake "$d" "$CF" "$CF" active "$CF" "$CF" no
printf 'CLOUDFLARE_API_TOKEN=made-up-zone-read\n' >"$d/.env"
rc=$(run "$d")
[ "$rc" -eq 1 ] && grep -q 'Zone → DNS' "$d/out" \
  && ok "a token that cannot read DNS records is not done, and the fix is named" || bad "DNS refusal passed (rc=$rc): $(cat "$d/out")"

finish
