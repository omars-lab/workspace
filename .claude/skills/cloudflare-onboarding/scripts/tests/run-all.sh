#!/usr/bin/env bash
# run-all.sh - every test for the cloudflare-onboarding scripts. Made-up values,
# throwaway repos under a temp folder; nothing touches a real repo, Cloudflare,
# GitHub or LastPass. Needs Node 20+ on PATH (dotenvx).
# Run: bash ~/.claude/skills/cloudflare-onboarding/scripts/tests/run-all.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
failed=""
for t in check-env-encrypted env-set formats cf-token-check cf-zone-check push-secrets install; do
  bash "$here/$t.test.sh" || failed="$failed $t"
  echo ""
done
if [ -n "$failed" ]; then
  echo "FAILED:$failed"
  exit 1
fi
echo "all seven test files passed"
