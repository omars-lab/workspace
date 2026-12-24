#!/usr/bin/env bash
# run-dir.sh — where a tuning run's saved answers go: one folder per run, outside git.
#   source scripts/run-dir.sh; OUT="$(tuning_run_dir <label>)"
#   -> $TUNING_DATA/<UTC time, ISO basic: 2026-12-08T085600Z>-<label>/, created.
#   env: TUNING_DATA (default: iCloud CloudDesktop/data/tuning). Answers can quote private
#   prompt text and add up to megabytes per day, so they live there; records/bench-log.jsonl
#   keeps the summary line, with out_dir naming the folder.
#   Self-test: scripts/run-dir.sh --test
TUNING_DATA="${TUNING_DATA:-$HOME/Library/Mobile Documents/com~apple~CloudDocs/CloudDesktop/data/tuning}"
tuning_run_dir() {
  local label="${1:?label}" slug dir
  [ -d "$TUNING_DATA" ] || { echo "ev=error msg=\"no tuning data folder at $TUNING_DATA; create it or set TUNING_DATA\"" >&2; return 2; }
  slug="$(printf '%s' "$label" | tr -c 'A-Za-z0-9._-' '-' | sed -E 's/-+/-/g; s/^-//; s/-$//' | cut -c1-80)"
  dir="$TUNING_DATA/$(date -u +%Y-%m-%dT%H%M%SZ)-${slug:-run}"
  mkdir -p "$dir" && printf '%s\n' "$dir"
}
if [ "${BASH_SOURCE[0]}" = "$0" ] && [ "${1:-}" = "--test" ]; then
  T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; fail=0
  _t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
  d="$(TUNING_DATA="$T" tuning_run_dir 'serving-G omlx/0.8.5')"
  _t "folder is created"                    '[ -d "$d" ]'
  _t "name is ISO time then a safe label"   'basename "$d" | grep -Eq "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{6}Z-serving-G-omlx-0.8.5$"'
  _t "missing data folder fails loud"       '! TUNING_DATA="$T/nope" tuning_run_dir x 2>/dev/null'
  exit $fail
fi
