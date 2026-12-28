#!/usr/bin/env bash
# Open each link in the browser Omar uses for that site. Prints one line per link.
#
#   github.com, gist.github.com              -> Firefox, Personal profile
#   developer.lametric.com                   -> Firefox, Personal profile (its Tampermonkey helper)
#   shopify, cloudflare, supabase dashboards -> Google Chrome
#   anything else                            -> the Mac's default browser
#
# Usage: open-link.sh <url> [<url> ...]
set -uo pipefail

FF_PROFILE_NAME="${FF_PROFILE_NAME:-Personal}"
FF_ROOT="$HOME/Library/Application Support/Firefox"
FF_BIN="/Applications/Firefox.app/Contents/MacOS/firefox"

ff_profile_dir() {
  local db rel
  db="$(ls "$FF_ROOT/Profile Groups/"*.sqlite 2>/dev/null | head -1)"
  [ -n "$db" ] && rel="$(sqlite3 -readonly "file:$db?immutable=1" \
    "select path from Profiles where name='$FF_PROFILE_NAME' limit 1" 2>/dev/null)"
  [ -n "${rel:-}" ] && printf '%s/%s' "$FF_ROOT" "$rel"
}

[ $# -gt 0 ] || { echo "usage: open-link.sh <url> [<url> ...]" >&2; exit 2; }

for url in "$@"; do
  host="$(printf '%s' "$url" | sed -E 's#^[a-z]+://##; s#[/?].*##; s#:.*##' | tr 'A-Z' 'a-z')"
  case "$host" in
    github.com|*.github.com|developer.lametric.com)
      dir="$(ff_profile_dir)"
      if [ -n "$dir" ]; then
        "$FF_BIN" --profile "$dir" --new-tab "$url" >/dev/null 2>&1 &
        echo "firefox ($FF_PROFILE_NAME)  $url"
      else
        open -a Firefox "$url"; echo "firefox (profile '$FF_PROFILE_NAME' not found, used last one)  $url"
      fi ;;
    *shopify.com|*myshopify.com|*cloudflare.com|*supabase.com|*supabase.co)
      open -a "Google Chrome" "$url"; echo "chrome  $url" ;;
    *)
      open "$url"; echo "default browser  $url" ;;
  esac
done
