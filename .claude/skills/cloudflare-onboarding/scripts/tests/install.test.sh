#!/usr/bin/env bash
# install.test.sh - installing into a repo: the scripts are copied in (so a
# fresh clone has them), the ignore rules let the encrypted copy be committed
# and keep the plaintext and the key out, the commit check really refuses a
# plaintext value, and running it twice changes nothing more.
# Run: bash scripts/tests/install.test.sh
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

INSTALL="$SKILL_SCRIPTS/install.sh"
inst() { ( cd "$1" && bash "$INSTALL" . "${@:2}" ) >"$1/out" 2>"$1/err"; echo $?; }
ignored()     { git -C "$1" check-ignore -q "$2"; }

echo "install:"

# A - shaped like hifth: `.env.*` ignored, hooks in .githooks, the hook only runs make.
d=$(sandbox)
printf 'node_modules\n.env\n.env.*\n!.env.example\n' >"$d/.gitignore"
mkdir -p "$d/.githooks"
printf '#!/usr/bin/env sh\nexec make -s pre-commit\n' >"$d/.githooks/pre-commit"; chmod +x "$d/.githooks/pre-commit"
git -C "$d" config core.hooksPath .githooks
printf 'pre-commit:\n\t@echo checks\n' >"$d/Makefile"
before_hook=$(cat "$d/.githooks/pre-commit")
rc=$(inst "$d")
[ -f "$d/scripts/env/check-env-encrypted.sh" ] && [ -f "$d/scripts/env/env-set.sh" ] && [ -f "$d/scripts/env/lib/dotenvx.sh" ] \
  && ok "the scripts are copied into the repo" || bad "scripts/env/ is missing files: $(ls "$d/scripts/env" 2>&1)"
[ ! -e "$d/scripts/env/tests" ] && ok "the tests are not copied" || bad "tests were copied into the repo"
grep -q '^include env.mk' "$d/Makefile" && ok "the Makefile includes env.mk" || bad "no include line"
touch "$d/.env" "$d/.env.keys" "$d/.env.encrypted" "$d/.env.production.encrypted" "$d/.env.example"
ignored "$d" .env && ok ".env stays ignored" || bad ".env is NOT ignored"
ignored "$d" .env.keys && ok ".env.keys stays ignored" || bad "THE PRIVATE KEY IS NOT IGNORED"
ignored "$d" .env.encrypted && bad ".env.encrypted is still ignored (cannot be committed)" || ok ".env.encrypted can be committed"
ignored "$d" .env.production.encrypted && bad ".env.production.encrypted is ignored" || ok "other encrypted copies can be committed"
[ "$(cat "$d/.githooks/pre-commit")" = "$before_hook" ] && ok "a hook that only runs make is left alone" || bad "the make-only hook was edited"
[ "$rc" -eq 3 ] && grep -q 'env-check-staged' "$d/out" \
  && ok "it says the one step left: add env-check-staged to make pre-commit (exit 3)" \
  || bad "the step left was not reported (rc=$rc): $(cat "$d/out" "$d/err")"
( cd "$d" && make -s -n env-check >/dev/null 2>&1 ) && ok "make env-check exists" || bad "make env-check is not defined"
cp "$d/.gitignore" "$d/gi.1"; cp "$d/Makefile" "$d/mk.1"
inst "$d" >/dev/null
cmp -s "$d/.gitignore" "$d/gi.1" && cmp -s "$d/Makefile" "$d/mk.1" \
  && ok "running it again changes nothing" || bad "a second run changed .gitignore or the Makefile"

# B - no committed hooks: it makes one, and the hook really refuses a plaintext commit.
# A local .git/hooks/pre-commit (this laptop's git template puts a leak scanner
# there) must keep running: setting core.hooksPath would otherwise switch it off.
d=$(sandbox)
printf '#!/bin/sh\ntouch "$(git rev-parse --show-toplevel)/old-hook-ran"\n' >"$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
rc=$(inst "$d")
[ "$rc" -eq 0 ] && ok "a repo with no hooks installs cleanly" || bad "install failed (rc=$rc): $(cat "$d/err")"
[ "$(git -C "$d" config core.hooksPath)" = ".githooks" ] && [ -x "$d/.githooks/pre-commit" ] \
  && ok "it makes .githooks/pre-commit and points git at it" || bad "no hook was set up"
printf 'TOKEN=plaintext-made-up\n' >"$d/.env.encrypted"
git -C "$d" add -f .env.encrypted
if ( cd "$d" && git commit -q -m plaintext ) >/dev/null 2>&1; then
  bad "A PLAINTEXT .env.encrypted WAS COMMITTED"
else
  ok "the hook refuses a plaintext commit"
fi
printf 'DOTENV_PUBLIC_KEY="02ab"\nTOKEN="encrypted:BBmadeup"\n' >"$d/.env.encrypted"
git -C "$d" add -f .env.encrypted
( cd "$d" && git add scripts .githooks .gitignore Makefile env.mk && git commit -q -m ok ) >/dev/null 2>&1 \
  && ok "and lets an encrypted one through" || bad "the hook refused an encrypted file"
[ -f "$d/old-hook-ran" ] && ok "the repo's old local hook still runs" || bad "the old .git/hooks/pre-commit was switched off"

# C - husky: the check is added to its pre-commit, once.
d=$(sandbox)
mkdir -p "$d/.husky"; printf 'npx lint-staged\n' >"$d/.husky/pre-commit"
inst "$d" >/dev/null; inst "$d" >/dev/null
[ "$(grep -c 'check-env-encrypted.sh --staged' "$d/.husky/pre-commit")" = "1" ] \
  && ok "husky's pre-commit gets the check exactly once" || bad "husky hook: $(cat "$d/.husky/pre-commit")"
grep -q 'lint-staged' "$d/.husky/pre-commit" && ok "and keeps what was there" || bad "the husky hook lost its lines"

# D - session start: merged into .claude/settings.json, keeping what is there.
d=$(sandbox)
mkdir -p "$d/.claude"
printf '{"permissions":{"allow":["Bash(ls)"]},"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"echo hi"}]}]}}\n' >"$d/.claude/settings.json"
inst "$d" --session-start >/dev/null; inst "$d" --session-start >/dev/null
python3 - "$d/.claude/settings.json" <<'PY' && ok "the token check joins the session-start hooks, once, keeping the rest" || bad "settings.json: $(cat "$d/.claude/settings.json")"
import json, sys
s = json.load(open(sys.argv[1]))
cmds = [h["command"] for g in s["hooks"]["SessionStart"] for h in g["hooks"]]
assert cmds.count("echo hi") == 1, cmds
assert sum("cf-token-check.py --session-start" in c for c in cmds) == 1, cmds
assert s["permissions"]["allow"] == ["Bash(ls)"]
PY
# ...and the command really runs the way Claude Code runs it, from anywhere, never blocking.
cmd=$(python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); print([h["command"] for g in s["hooks"]["SessionStart"] for h in g["hooks"] if "cf-token-check" in h["command"]][0])' "$d/.claude/settings.json")
( cd / && CLAUDE_PROJECT_DIR="$d" sh -c "$cmd" ) >"$d/ss.out" 2>&1; ssrc=$?
[ "$ssrc" -eq 0 ] && grep -q 'no Cloudflare token saved yet' "$d/ss.out" \
  && ok "the session-start command runs as written and says no token yet" || bad "session-start command (rc=$ssrc): $(cat "$d/ss.out")"

# E - an env.mk the skill did not write is never overwritten.
d=$(sandbox)
printf 'mine:\n\t@true\n' >"$d/env.mk"
rc=$(inst "$d")
[ "$rc" -ne 0 ] && grep -q '^mine:' "$d/env.mk" && ok "someone else's env.mk is refused, not overwritten" \
  || bad "env.mk was overwritten or accepted (rc=$rc)"

# G - a fresh clone: .githooks/pre-commit is committed but core.hooksPath is not set yet.
# Re-running the installer switches the hook on and keeps the owner's own lines.
d=$(sandbox)
inst "$d" >/dev/null
git -C "$d" config --unset core.hooksPath
printf 'echo owner-line\n' >>"$d/.githooks/pre-commit"
rc=$(inst "$d")
[ "$(git -C "$d" config core.hooksPath)" = ".githooks" ] && ok "a fresh clone gets the hook switched on" || bad "core.hooksPath not set on a fresh clone"
grep -q 'owner-line' "$d/.githooks/pre-commit" && ok "and the committed hook keeps the owner's lines" || bad "the committed hook was overwritten"
[ "$(grep -c 'check-env-encrypted.sh --staged' "$d/.githooks/pre-commit")" = "1" ] && ok "with the check in it once" || bad "check count wrong"

# H - other local hooks in .git/hooks keep running once git is pointed at .githooks.
d=$(sandbox)
printf '#!/bin/sh\ntouch "$(git rev-parse --show-toplevel)/commit-msg-ran"\n' >"$d/.git/hooks/commit-msg"; chmod +x "$d/.git/hooks/commit-msg"
printf '#!/bin/sh\nexit 1\n' >"$d/.git/hooks/pre-push.sample"; chmod +x "$d/.git/hooks/pre-push.sample"
inst "$d" >/dev/null
( cd "$d" && git add scripts .githooks .gitignore Makefile env.mk && git commit -q -m ok ) >/dev/null 2>&1
[ -f "$d/commit-msg-ran" ] && ok "a local commit-msg hook still runs" || bad "the local commit-msg hook was switched off"
[ ! -e "$d/.githooks/pre-push.sample" ] && [ ! -e "$d/.githooks/pre-push" ] && ok "sample hooks are ignored" || bad "a .sample hook was passed through"

# I - a hooks folder outside the repo (shared by other repos) is never edited.
d=$(sandbox); shared="$d/../shared-hooks.$$"
mkdir -p "$shared"; printf '#!/bin/sh\necho shared\n' >"$shared/pre-commit"; chmod +x "$shared/pre-commit"
cp "$shared/pre-commit" "$d/shared.before"
git -C "$d" config core.hooksPath "$(cd "$shared" && pwd)"
rc=$(inst "$d")
cmp -s "$shared/pre-commit" "$d/shared.before" && ok "a hooks folder outside the repo is left alone" || bad "THE SHARED HOOK WAS EDITED"
[ "$rc" -eq 3 ] && grep -qi 'outside' "$d/out" && ok "and it says why, as the step left (exit 3)" || bad "outside hooks folder not reported (rc=$rc): $(cat "$d/out" "$d/err")"
rm -rf "$shared"

# F - end to end through make, in an installed repo (needs Node 20+ for dotenvx).
d=$(sandbox)
inst "$d" >/dev/null
( cd "$d" && printf 'made-up-e2e-value\n' | make -s env-set NAME=CLOUDFLARE_API_TOKEN ) >"$d/out" 2>&1 \
  && ok "make env-set saves a value in an installed repo" || bad "make env-set: $(cat "$d/out")"
( cd "$d" && make -s env-check ) >"$d/out" 2>&1 \
  && ok "make env-check passes right after" || bad "make env-check: $(cat "$d/out")"
grep -q 'made-up-e2e' "$d/out" && bad "env-check printed the value" || true
( cd "$d" && git add .env.encrypted && make -s env-check-staged ) >/dev/null 2>&1 \
  && ok "the encrypted copy can be staged and passes the commit check" || bad "staging .env.encrypted failed the check"
( cd "$d" && git add .env ) >/dev/null 2>&1 && bad "git let the plaintext .env be staged" || ok "git refuses to stage the plaintext .env (ignored)"
# Running the scripts leaves no Python cache in the repo to be staged by mistake
# (it got staged in hifth, 2026-11-11, whose .gitignore has no __pycache__ line).
for s in cf-zone-check.py cf-token-check.py push-secrets.py; do ( cd "$d" && python3 "scripts/env/$s" --help ) >/dev/null 2>&1; done
[ -z "$(find "$d/scripts/env" -name __pycache__)" ] && ok "running the scripts leaves no Python cache in the repo" \
  || bad "a __pycache__ folder was left in scripts/env"

finish
