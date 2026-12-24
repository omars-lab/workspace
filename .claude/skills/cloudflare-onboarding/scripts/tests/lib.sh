#!/usr/bin/env bash
# Shared helpers for this skill's tests. Every test works in a throwaway repo
# under a temp folder, with made-up values only.
#
# Why GIT_DIR and friends are cleared: when a test runs from inside a git hook,
# git sets GIT_DIR / GIT_INDEX_FILE for the hook, and a test's `git init` /
# `git add` would then act on the REAL repo instead of the throwaway one (it
# happened in hifth on 2026-11-09: the real repo was turned bare and a key was
# staged). Clearing them makes every git call below hit the sandbox.
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR GIT_PREFIX

SKILL_SCRIPTS=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
pass=0; fail=0
ok()  { echo "  ok   - $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL - $1"; fail=$((fail + 1)); }

SANDBOX_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/cf-onboarding-test.XXXXXX")
# KEEP_SANDBOX=1 leaves the folders behind for a look after a failure.
[ "${KEEP_SANDBOX:-0}" = 1 ] || trap 'rm -rf "$SANDBOX_ROOT"' EXIT

sandbox() {
  local d
  d=$(mktemp -d "$SANDBOX_ROOT/repo.XXXXXX")
  git -C "$d" init -q
  git -C "$d" config user.email test@example.invalid
  git -C "$d" config user.name test
  printf '%s' "$d"
}

# stage <dir> <path> <<'EOF' ... : write a file and git add it.
stage() {
  mkdir -p "$(dirname "$1/$2")"
  cat >"$1/$2"
  git -C "$1" add -f "$2"
}

finish() {
  echo ""
  echo "$pass passed, $fail failed"
  [ "$fail" -eq 0 ]
}
