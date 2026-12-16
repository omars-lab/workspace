#!/usr/bin/env bash
# terminal-shortcuts.sh: set up the "save tmux scrollback" shortcut from code.
#
# Why: one key saves the current tmux pane's whole history to
#   <folder the tmux session started in>/<that folder's name>-log.log
# and the setup lives in this repo instead of in clicks.
#
# What it changes (only with --apply; the default is a dry run that changes nothing):
#   1. ~/.tmux.conf becomes a link to profiles/tmux.conf in the main checkout.
#      An existing ~/.tmux.conf is moved to ~/.tmux.conf.bak-<UTC time> first, never deleted.
#   2. A running tmux server reloads it (tmux source-file), so prefix + S works at once.
#   3. iTerm2's global key map gets Cmd+Shift+L -> "send hex 0x02 0x53" (C-b S).
#      A key already mapped to something else stops the script; it is never overwritten.
#      iTerm2 3.4.x reads this map only at start, so quit and reopen iTerm2 once.
#      tmux sessions keep running across that; reattach with `tmux attach`.
#
# Usage:   setup/terminal-shortcuts.sh            # dry run: says what it would do
#          setup/terminal-shortcuts.sh --apply    # does it
# Log:     ~/Library/Logs/terminal-shortcuts.log (ev= lines, UTC)
# Env (for tests): TS_HOME, TS_REPO, TS_ITERM_DOMAIN, TS_TMUX (tmux command, e.g. "tmux -L test")
# Design:  docs/designs/tmux-scrollback-log.md
set -euo pipefail

apply=0
case "${1:-}" in
  --apply) apply=1 ;;
  ""|--dry-run) ;;
  *) echo "usage: $0 [--dry-run|--apply]" >&2; exit 2 ;;
esac

home="${TS_HOME:-$HOME}"
repo="${TS_REPO:-${DIRS_ENVIRONMENT:-$HOME/Workspace/git/workspace}}"
domain="${TS_ITERM_DOMAIN:-com.googlecode.iterm2}"
tmux_cmd="${TS_TMUX:-tmux}"
log_file="$home/Library/Logs/terminal-shortcuts.log"
mkdir -p "$(dirname "$log_file")"

log() { local line; line="$(date -u +%Y-%m-%dT%H:%M:%SZ) pid=$$ $*"; echo "$line" >&2; echo "$line" >> "$log_file"; }
fail() { log "ev=terminal_shortcuts_fail $1"; exit 1; }
do_or_say() { if [ "$apply" = 1 ]; then "$@"; else log "ev=dry_run would_run=\"$*\""; fi; }

log "ev=terminal_shortcuts_start mode=$([ "$apply" = 1 ] && echo apply || echo dry_run) repo=$repo"

# 1. ~/.tmux.conf -> profiles/tmux.conf
target="$repo/profiles/tmux.conf"
dst="$home/.tmux.conf"
[ -f "$target" ] || fail "reason=no_profile file=$target fix=\"merge the tmux-scrollback-log PR into the main checkout first\""
if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$target" ]; then
  log "ev=tmux_conf state=already_linked dst=$dst"
else
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    backup="$dst.bak-$(date -u +%Y%m%dT%H%M%SZ)"
    missing=$(grep -vxF -f "$target" "$dst" 2>/dev/null | grep -cv '^\s*\(#.*\)\?$' || true)
    log "ev=tmux_conf_backup from=$dst to=$backup lines_not_in_profile=$missing"
    do_or_say mv "$dst" "$backup"
  fi
  do_or_say ln -s "$target" "$dst"
  log "ev=tmux_conf state=$([ "$apply" = 1 ] && echo linked || echo would_link) dst=$dst target=$target"
fi

# 2. Reload a running tmux server.
if $tmux_cmd info >/dev/null 2>&1; then
  do_or_say $tmux_cmd source-file "$dst"
  log "ev=tmux_reload state=$([ "$apply" = 1 ] && echo reloaded || echo would_reload)"
else
  log "ev=tmux_reload state=no_server msg=\"the binding loads when tmux next starts\""
fi

# 3. iTerm2 global key: Cmd+Shift+L sends C-b S.
#    Key format "<char>-<modifiers>-<keycode>": L is char 0x4c (0x6c lower case), keycode 0x25;
#    Cmd+Shift = 0x100000 + 0x20000. Action 11 = Send Hex Codes.
want_text="0x02 0x53"
entry='<dict><key>Action</key><integer>11</integer><key>Keycode</key><integer>37</integer><key>Modifiers</key><integer>1179648</integer><key>Text</key><string>0x02 0x53</string><key>Version</key><integer>1</integer></dict>'
current=$(defaults export "$domain" - 2>/dev/null || echo '<plist version="1.0"><dict/></plist>')
for key in 0x4c-0x120000-0x25 0x6c-0x120000-0x25; do
  state=$(printf '%s' "$current" | /usr/bin/python3 -c '
import plistlib, sys
d = plistlib.loads(sys.stdin.buffer.read()).get("GlobalKeyMap", {})
e = d.get(sys.argv[1])
if e is None: print("absent")
elif e.get("Action") == 11 and e.get("Text") == sys.argv[2]: print("same")
else: print("other")' "$key" "$want_text")
  case "$state" in
    same)   log "ev=iterm_key state=already key=$key" ;;
    other)  fail "reason=key_taken key=$key fix=\"Cmd+Shift+L is already mapped in iTerm2 Settings > Keys; remove that mapping or pick another key in this script\"" ;;
    absent) do_or_say defaults write "$domain" GlobalKeyMap -dict-add "$key" "$entry"
            log "ev=iterm_key state=$([ "$apply" = 1 ] && echo added || echo would_add) key=$key" ;;
  esac
done

iterm_version=$(defaults read /Applications/iTerm.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo unknown)
log "ev=terminal_shortcuts_done iterm=$iterm_version next=\"quit and reopen iTerm2 once so Cmd+Shift+L loads (3.4.x reads keys at start); do not edit Settings > Keys before that, or iTerm2 writes its old copy back. prefix + S works now.\""
