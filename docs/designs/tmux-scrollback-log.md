# Design: save tmux scrollback with one key

Status: built and tested on 2026-12-16 (branch `tmux-scrollback-log`).

## Goal

One keyboard shortcut saves the current tmux pane's whole history to a log file:

```
<parent of the folder the tmux session started in>/<that folder's name>-log.log
(beside the folder, not inside it; changed 2026-12-17 at Omar's request so the log is a sibling
of the folder, like the DA session's log and start tarball)
```

It replaces typing `C-b :` then `capture-pane -S -; save-buffer <folder>/<name>-log.log;
delete-buffer` by hand. The setup is code in this repo, applied by one script, not clicks in
Preferences.

"Good enough" means:
- The shortcut writes the full history, with wrapped lines joined.
- It works for any folder name.
- It leaves no buffer behind.
- It shows a confirmation.
- It is applied by a script with a dry run, which never loses an existing file or key mapping.

## Decisions (Omar, 2026-12-16)

| Ask | His words |
|---|---|
| A shortcut that saves the pane log into the folder tmux started in | "create a log file in the folder we started tmux in ... capture-pane -S -; save-buffer <folder>/<folder-basename>-log.log; delete-buffer" |
| A keyboard shortcut for it | "can we assign it a keyboard shortcut?" |
| The configuration is code | "can we have this configuration driven by code?" |
| A design doc, with research | "create a design.md and do /deep-research as needed" |

## What it is

```
Cmd+Shift+L in iTerm2  ──sends──>  C-b S  ──tmux runs──>
  capture-pane -J -S - -b scrollback-save          (whole history into a named buffer)
  save-buffer  -b scrollback-save '#{d:session_path}/#{b:session_path}-log.log'
  delete-buffer -b scrollback-save
  display-message -d 3000 'Saved …'
```

| Piece | File |
|---|---|
| The tmux binding, `prefix + S` | `profiles/tmux.conf` (linked to `~/.tmux.conf`) |
| The iTerm2 shortcut, Cmd+Shift+L → hex `0x02 0x53` | Written by the script into iTerm2's global key map |
| The script that applies both, dry run by default | `setup/terminal-shortcuts.sh [--apply]` |
| The link on a fresh laptop | `backup/reload-laptop.sh` (`symlink_by_force … profiles/tmux.conf`) |

## Why each choice

- **A one-line binding, not a plugin.** The tmux-logging plugin can save full history. It would
  need its plugin manager (TPM), two settings its README does not document, and four prefix keys.
  It also runs `capture-pane` without naming a pane. A single `bind-key` is the simpler standard
  way. The plugin is worth it only if continuous logging (`pipe-pane`) is wanted too.
- **A named buffer, not `run-shell`.** This is the same sequence Omar types by hand. No shell runs,
  so folder names need no quoting: `save-buffer` expands `#{…}` formats in its path itself.
  - The `run-shell` version first tested here broke on folder names containing `"` or `$`.
  - It is safe only with `#{q;b:session_path}`.
  - Two other forms look right but fail. `#{q:#{b:…}}` does not quote. `#{q:b:…}` expands to an
    empty string.
- **`-J`.** It joins lines the terminal wrapped, so the log reads like the original output. In an
  80-column pane, 300 long lines gave 305 lines with `-J` and 606 without it. `-e` (colour codes)
  and `-N` (trailing spaces) are left off for a plain-text log.
- **`prefix + S`.** `S` is free in tmux's default keys. `s` is the session list and `L` is taken.
  A prefix key also works in any terminal and over ssh. A no-prefix key (`bind -n`) would take
  that key away from every program in the pane.
- **Cmd+Shift+L through iTerm2.** tmux never sees the Cmd key, so a Cmd shortcut has to be an
  iTerm2 key mapping that sends `C-b S`. No top-level iTerm2 menu item uses L; submenus were not
  checked.
- **iTerm2's global key map, written with `defaults`.** The installed iTerm2 is 3.4.8, and the
  research ruled out the other ways:
  - **Dynamic profiles.** They replace the parent profile's whole key map, so all 52 existing
    mappings would have to be copied in.
  - **A custom settings folder.** It puts the whole settings file under version control: far too
    much for one key.
  - **The Python API.** It is the only way that applies live on 3.4.8. But it needs the API
    runtime and an auth cookie, and its handling of these entries is untested.
  - **`defaults write GlobalKeyMap -dict-add`.** This is the simplest way. It adds one entry and
    keeps the others. Its cost: iTerm2 3.4.x reads the map only at start, so iTerm2 needs one
    restart. tmux sessions keep running through that. iTerm2 3.5 and later reload it live.
- **The entry format copies the one iTerm2 already wrote here:**
  - The key is `"<char>-<modifiers>-<keycode>"`, with fields `Action`, `Keycode`, `Modifiers`,
    `Text` and `Version`.
  - Cmd+Shift is `0x120000`, and Action 11 is Send Hex Codes.
  - It is written for both `L` (`0x4c`) and `l` (`0x6c`), because it is not confirmed which one
    3.4.8 matches.

## Tried and dropped

- **The `run-shell 'tmux capture-pane -p … > "#{session_path}/…"'` binding.** It worked with
  spaces but not with `"` or `$` in the folder name.
- **`bind -n C-S-L` (Ctrl+Shift+L, no iTerm2 setup).** It is likely to work, because tmux 3.5+
  asks the terminal for extended keys and iTerm2 allows it by default. But that was confirmed only
  in current iTerm2 source, not on 3.4.8. Cmd+Shift+L through iTerm2 is certain. If wanted later,
  test it with `tmux bind -n C-S-L list-keys` and press the chord.
- **Option (M-) keys.** iTerm2's Option key types characters such as `ß` by default, so tmux never
  sees M-. Making it work means changing the profile's Option key, which loses accented characters.

## Known limits

- **Each save overwrites the file.** That is fine, because every save holds the full history. A
  line is lost only if the history was cleared, or rolled past the 100000-line limit, between saves.
- **All panes in one session share one file name.** A save from one pane replaces another pane's
  log. Add `#{pane_index}` to the name if that matters.
- **The file can end with blank lines** from the empty part of the screen.
- **A `%` in a folder name** may be changed by tmux's format expansion. This is untested.

## Verified (2026-12-16)

- **Real key path.** A test tmux server loaded `profiles/tmux.conf`. A client attached, and
  `send-keys -K C-b S` was sent through it. This wrote all 300 lines to `key test 'q"$-log.log`
  in a folder of that name, and left no buffer.
- **Script in a sandbox** (fake home, scratch iTerm2 settings domain, separate tmux server):
  - The dry run changed nothing.
  - `--apply` backed up the old `~/.tmux.conf`, linked the new one, reloaded tmux, and added both
    key entries while keeping the existing one.
  - A second run reported "already" for each part.
  - A key mapped to something else stopped the script with the fix.

## Open

- **Apply it, waits on Omar.** First merge this branch. Then run `setup/terminal-shortcuts.sh`
  (dry run), then `--apply`, then quit and reopen iTerm2 once. Press Cmd+Shift+L in a tmux pane.
- **Upgrade iTerm2 (optional).** iTerm2 3.4.8 is old, and 3.5+ reloads key changes without a
  restart.

## Research

`docs/designs/tmux-scrollback-log-research/`:
- `report.md` is the combined report.
- `tmux_side.md`, `iterm_as_code.md` and `terminal_agnostic_keys.md` are the three sets of notes.
  Each source is marked as fetched or only seen as a snippet.
