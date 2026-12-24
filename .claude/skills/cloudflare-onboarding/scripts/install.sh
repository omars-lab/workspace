#!/usr/bin/env bash
# install.sh <repo> [--session-start] — set a repo up to keep its secrets the
# cloudflare-onboarding way. Safe to run again: a second run changes nothing.
#
# What it does, in order:
#   1. copies the scripts into <repo>/scripts/env/  (a fresh clone needs no skill)
#   2. writes <repo>/env.mk and adds `include env.mk` to the Makefile
#   3. fixes .gitignore so .env and .env.keys stay out and .env*.encrypted can go in,
#      then asks git to confirm it, and fails loudly if git disagrees
#   4. wires the plaintext check into the repo's pre-commit hook
#   5. with --session-start: adds the token check to .claude/settings.json
#
# Exit 0 done / 1 refused or failed / 3 done except one step it will not do
# itself (it prints the step).
set -uo pipefail

SKILL="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${1:-}"; shift || true
SESSION_START=0
for a in "$@"; do
  case "$a" in
    --session-start) SESSION_START=1 ;;
    *) echo "usage: $0 <repo> [--session-start]" >&2; exit 2 ;;
  esac
done
[ -n "$REPO" ] || { echo "usage: $0 <repo> [--session-start]" >&2; exit 2; }
ROOT=$(git -C "$REPO" rev-parse --show-toplevel 2>/dev/null) || { echo "ERROR: $REPO is not inside a git repo" >&2; exit 1; }
cd "$ROOT" || exit 1

die() { echo "ERROR: $*" >&2; exit 1; }
LEFT=""   # a step the owner has to take, printed at the end

# ── 1. scripts ──────────────────────────────────────────────────────────────
FILES="check-env-encrypted.sh env-set.sh env-sync.sh env-keys.sh cf-token-check.py cf-zone-check.py push-secrets.py lib/dotenvx.sh lib/envfile.py lib/formats.py"
mkdir -p scripts/env/lib
for f in $FILES; do
  [ -f "$SKILL/scripts/$f" ] || die "the skill is missing scripts/$f"
  if ! cmp -s "$SKILL/scripts/$f" "scripts/env/$f"; then
    cp "$SKILL/scripts/$f" "scripts/env/$f"
    echo "  copied     scripts/env/$f"
  fi
done
chmod +x scripts/env/*.sh scripts/env/*.py

# ── 2. env.mk and the Makefile ──────────────────────────────────────────────
MARK="# written by cloudflare-onboarding"
if [ -f env.mk ] && ! head -1 env.mk | grep -qF "$MARK"; then
  die "env.mk exists and was not written by this skill. Not overwriting it.
  Move it aside (or rename its targets into your Makefile), then run this again."
fi
if ! cmp -s "$SKILL/templates/env.mk" env.mk; then
  cp "$SKILL/templates/env.mk" env.mk
  echo "  wrote      env.mk"
fi
if [ ! -f Makefile ]; then
  printf 'include env.mk\n' > Makefile
  echo "  wrote      Makefile (include env.mk)"
elif ! grep -qE '^-?include[[:space:]]+env\.mk' Makefile; then
  printf '\ninclude env.mk\n' >> Makefile
  echo "  added      include env.mk to the Makefile"
fi

# ── 3. .gitignore ───────────────────────────────────────────────────────────
# Order matters: the ! exceptions must come after `.env.*`, so missing lines are
# appended at the end, never inserted.
touch .gitignore
added=0
for line in '.env' '.env.*' '!.env.example' '!.env.encrypted' '!.env.*.encrypted'; do
  if ! grep -qxF -- "$line" .gitignore; then
    if [ "$added" = 0 ]; then
      [ -s .gitignore ] && [ -n "$(tail -c1 .gitignore)" ] && echo >> .gitignore
      echo "# cloudflare-onboarding: plaintext .env and the key stay out; encrypted copies go in" >> .gitignore
      added=1
    fi
    echo "$line" >> .gitignore
    echo "  added      $line to .gitignore"
  fi
done
for p in .env .env.keys .env.local; do
  git check-ignore -q --no-index "$p" || die "git does not ignore $p after the .gitignore change. Fix .gitignore by hand: a later rule is letting it in."
done
for p in .env.encrypted .env.production.encrypted; do
  git check-ignore -q --no-index "$p" && die "git still ignores $p, so it cannot be committed. A rule in .gitignore (or a parent folder's) wins over !$p."
done

# ── 4. the pre-commit hook ──────────────────────────────────────────────────
CHECK='sh scripts/env/check-env-encrypted.sh --staged || exit 1'
CHAIN_MARK='git rev-parse --git-common-dir'
LOCAL_HOOKS="$(git rev-parse --git-common-dir)/hooks"
left() { LEFT="${LEFT:+$LEFT
  }$*"; }
hooks_path=$(git config --get core.hooksPath || true)
OUTSIDE=0; SET_HOOKS_PATH=0
if [ -n "$hooks_path" ]; then
  # A relative hooksPath is relative to the repo root; an absolute or ~ one may be
  # a folder every repo on the machine shares, which this must never edit.
  inside=$(python3 -c 'import os,sys
r = os.path.realpath(sys.argv[1]); p = os.path.expanduser(sys.argv[2])
p = os.path.realpath(p if os.path.isabs(p) else os.path.join(r, p))
print(1 if p == r or p.startswith(r + os.sep) else 0)' "$ROOT" "$hooks_path")
  [ "$inside" = 1 ] || OUTSIDE=1
fi
if [ -f .husky/pre-commit ]; then
  hook=.husky/pre-commit
elif [ "$OUTSIDE" = 1 ]; then
  hook=""
  left "git runs this repo's hooks from $hooks_path, which is outside the repo (other repos may share it), so it was not edited.
  Either point this repo at its own hooks and run this again:   git config core.hooksPath .githooks
  or add this line near the top of that pre-commit, if only this repo uses it:   $CHECK"
elif [ -n "$hooks_path" ]; then
  hook="$hooks_path/pre-commit"
else
  # No hooks folder set. A hook in .git/hooks (often put there by a git template,
  # e.g. a leak scanner) is local only, so a fresh clone would lack the check.
  # Use a committed .githooks/ instead (a fresh clone may already have it), and
  # have it run the local hooks too, because pointing git at .githooks stops git
  # running .git/hooks by itself.
  hook=.githooks/pre-commit
  SET_HOOKS_PATH=1
fi

only_make() {
  # true when every line that does something is a call to make
  ! grep -vE '^[[:space:]]*(#|$)' "$1" | grep -vqE '^[[:space:]]*(exec[[:space:]]+)?make([[:space:]]|$)'
}

if [ -z "$hook" ]; then
  :   # outside the repo: reported as the step left
elif [ ! -f "$hook" ]; then
  mkdir -p "$(dirname "$hook")"
  {
    printf '#!/usr/bin/env sh\n# no plaintext secret may be committed (cloudflare-onboarding)\n%s\n' "$CHECK"
    if [ "$SET_HOOKS_PATH" = 1 ]; then
      printf '# then whatever this clone has in .git/hooks (git stops running it once core.hooksPath is set)\n'
      printf 'old="$(%s)/hooks/pre-commit"\n' "$CHAIN_MARK"
      printf 'if [ -x "$old" ]; then "$old" "$@" || exit 1; fi\n'
    fi
  } > "$hook"
  chmod +x "$hook"
  echo "  wrote      $hook"
elif grep -qF 'check-env-encrypted.sh --staged' "$hook"; then
  :
elif only_make "$hook"; then
  # The hook hands everything to make, so the check belongs in make's target,
  # not in the hook (some repos refuse checks written in the hook itself).
  if ! grep -q 'env-check-staged' Makefile; then
    left "Your pre-commit hook only runs make, so add the check there: put env-check-staged
  in your Makefile's pre-commit target, e.g.   pre-commit: env-check-staged"
  fi
else
  # After the shebang, never at the end: a hook that ends with `exec …` would never reach it.
  python3 - "$hook" "$CHECK" <<'PY'
import sys
path, check = sys.argv[1], sys.argv[2]
lines = open(path).read().splitlines(keepends=True)
at = 1 if lines and lines[0].startswith('#!') else 0
lines.insert(at, check + '\n')
open(path, 'w').writelines(lines)
PY
  echo "  added      the plaintext check to $hook"
fi

if [ "$SET_HOOKS_PATH" = 1 ]; then
  # Every other hook this clone has in .git/hooks gets a committed pass-through,
  # so pointing git at .githooks switches nothing off. Samples are skipped.
  for old in "$LOCAL_HOOKS"/*; do
    [ -f "$old" ] && [ -x "$old" ] || continue
    name=$(basename "$old")
    case "$name" in *.sample) continue ;; esac
    if [ "$name" = pre-commit ]; then
      grep -qF "$CHAIN_MARK" "$hook" || left "$hook does not run this clone's own .git/hooks/pre-commit, which git will now skip. Add a line to it that does."
      continue
    fi
    if [ ! -f ".githooks/$name" ]; then
      {
        printf '#!/usr/bin/env sh\n# runs this clone'"'"'s own .git/hooks/%s, which git skips once core.hooksPath is set (cloudflare-onboarding)\n' "$name"
        printf 'old="$(%s)/hooks/%s"\n' "$CHAIN_MARK" "$name"
        printf 'if [ -x "$old" ]; then exec "$old" "$@"; fi\n'
      } > ".githooks/$name"
      chmod +x ".githooks/$name"
      echo "  wrote      .githooks/$name (runs the local one)"
    elif ! grep -qF "$CHAIN_MARK" ".githooks/$name"; then
      left ".githooks/$name does not run this clone's own .git/hooks/$name, which git will now skip. Add a line to it that does."
    fi
  done
  if [ "$(git config --get core.hooksPath || true)" != .githooks ]; then
    git config core.hooksPath .githooks
    echo "  set        git config core.hooksPath .githooks (each new clone: run this installer, or that command)"
  fi
fi

# ── 5. session start ────────────────────────────────────────────────────────
if [ "$SESSION_START" = 1 ]; then
  mkdir -p .claude
  python3 - .claude/settings.json <<'PY'
import json, os, sys
path = sys.argv[1]
cmd = 'cd "$CLAUDE_PROJECT_DIR" && python3 scripts/env/cf-token-check.py --session-start'
s = json.load(open(path)) if os.path.exists(path) else {}
groups = s.setdefault('hooks', {}).setdefault('SessionStart', [])
if not any('cf-token-check.py --session-start' in h.get('command', '') for g in groups for h in g.get('hooks', [])):
    groups.append({'hooks': [{'type': 'command', 'command': cmd}]})
    with open(path, 'w') as f:
        json.dump(s, f, indent=2)
        f.write('\n')
    print('  added      the token check to .claude/settings.json (SessionStart)')
PY
fi

echo "  done       $(basename "$ROOT")"
if [ -n "$LEFT" ]; then
  echo ""
  echo "One step left:"
  echo "  $LEFT"
  exit 3
fi
