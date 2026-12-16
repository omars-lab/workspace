# Terminal-agnostic one-key tmux shortcut (root-table binding, no iTerm2 config)

Scope: bind a no-prefix key (M-S, M-l, C-S-l ...) in `~/.tmux.conf` only, to run a "save scrollback" command, on macOS + iTerm2 + tmux 3.8a, versus defining the shortcut in iTerm2.

Source status legend: **[fetched]** = page or file read in full; **[snippet]** = seen only as a search-result summary; **[local]** = checked on this Mac.

Machine facts checked locally (2026-12-16):
- tmux is **3.8a** [local, `tmux -V`]. With no config, `extended-keys off` and `extended-keys-format xterm` are the defaults [local, `tmux -f /dev/null show -s`].
- The installed iTerm2 is **3.4.8**, not 3.5/3.6 [local, `mdls kMDItemVersion /Applications/iTerm.app`]. The iTerm2 defaults quoted below come from the **current iTerm2 source (master, 3.7.x)**. Version 3.4.8 may differ, so update iTerm2 before relying on them.
- The Default profile has `"Option Key Sends" = 0` and `"Right Option Key Sends" = 0`, both Normal [local, `defaults read com.googlecode.iterm2`]. No CSI u, modifyOtherKeys or "changeable" keys are stored, so the built-in defaults apply.
- `~/.tmux.conf` holds only `history-limit 100000` and `mouse on` [local].

## 1. What does iTerm2 send for Option+key by default? Which setting makes tmux see M-x?

### Takeaway
iTerm2's default for both Option keys is **Normal**. Option+key then sends the macOS composed character (Option+s gives "ß", Option+l gives "¬"), not ESC+key, so tmux never sees `M-s` or `M-l`. To get M-x the profile must set Left/Right Option to **Esc+**, which is iTerm2 configuration again. There is one possible loophole: iTerm2 by default lets apps switch the **left** Option key to Esc+ with DECSET 1036. tmux could send that from `~/.tmux.conf` through a terminfo override, but this is untested (see Inferences).

### Cited Findings
- iTerm2 profile defaults in source: `KEY_OPTION_KEY_SENDS: @(OPT_NORMAL)`, `KEY_RIGHT_OPTION_KEY_SENDS: @(OPT_NORMAL)`, `KEY_LEFT_OPTION_KEY_CHANGEABLE: @YES`, `KEY_RIGHT_OPTION_KEY_CHANGEABLE: @NO` — [iTermProfilePreferences.m, gnachman/iTerm2 master](https://github.com/gnachman/iTerm2/blob/master/sources/Settings/iTermProfilePreferences.m) [fetched via GitHub API, lines ~1278-1291]
- The setting's description in source: "What left Option key sends: Normal, Meta, or Esc+" — same file [fetched]
- The Keys settings page offers Normal / Meta / Esc+ per key. Choosing Meta brings up a warning: "This option is useful for backward compatibility with older systems. The 'Esc+' option is recommended for most users." — [ProfilesKeysPages.swift](https://github.com/gnachman/iTerm2/blob/master/sources/Settings/Pages/ProfilesKeysPages.swift) [fetched]
- The "Apps can change this" checkbox under each Option key has the tooltip "When enabled, apps can cause this option key to send Esc+ using DECSET 1036. Note that on some external keyboards left and right option keys are swapped." — same file [fetched]
- Official docs: "For most users, selecting '+Esc' here is the right choice. The 'Meta' option sets the high bit of the input character, and is not compatible with modern systems." — [iTerm2 docs, Profiles > Keys](https://iterm2.com/documentation-preferences-profiles-keys.html) [fetched; the page does not state the default]
- In iTerm2's modifyOtherKeys key mapper, Option counts as a modifier only when its behavior is not `OPT_NORMAL` (`optionActsAsMeta = ... != OPT_NORMAL`). With Normal, Option still composes text — [iTermModifyOtherKeysMapper.m](https://github.com/gnachman/iTerm2/blob/master/sources/Keyboard/iTermModifyOtherKeysMapper.m) [fetched]
- tmux receives Meta as an ESC prefix (`M-a` arrives as `^[a`). Because of this, tmux waits `escape-time` after a lone ESC (the wiki says the default is 500 ms) — [tmux wiki: Modifier Keys](https://github.com/tmux/tmux/wiki/Modifier-Keys) [fetched]
- tmux sends the terminfo `smkx` string to the outer terminal when it starts a client tty (`tty_putcode(tty, TTYC_SMKX)` in `tty_start_tty`), and `rmkx` when it stops — [tmux tty.c master](https://github.com/tmux/tmux/blob/master/tty.c) [fetched raw, lines 423 and 570]

### Inferences
- With iTerm2 defaults, `bind -n M-S ...` or `bind -n M-l ...` in tmux **will not fire**. Option+S arrives as a Unicode character, not `ESC S`. The user can still get M-S with no Option key: press Esc, then Shift+S, within `escape-time`. That is two keystrokes, so it gains nothing over the prefix.
- **Untested loophole, zero iTerm2 clicks:** with the default "Left Option Key Changeable = YES", tmux can switch the left Option key to Esc+ through `~/.tmux.conf`. Append `\E[?1036h` to the `smkx` capability, for example `set -as terminal-overrides ',xterm*:smkx=\E[?1h\E=\E[?1036h'`. A matching `rmkx` resets it. Risks: (a) nobody has tested this here; (b) while tmux is attached, the left Option key stops typing accented or special characters (é, ß, ¬) in every program in that window; (c) it is a hack on terminfo strings, not a documented tmux feature; (d) right Option stays Normal by default ("changeable" is NO for it); (e) iTerm2 3.4.8 may predate the "changeable" setting.
- "Meta" (high-bit) mode is not a viable alternative. iTerm2 itself calls it legacy, and tmux expects the ESC prefix.

### Gaps
- Not tested live: what bytes iTerm2 3.4.8 or 3.6 actually sends for Option+S with tmux attached. This needs `cat -v` in an interactive iTerm2 window, which this research could not drive.
- Not confirmed which iTerm2 release first shipped "Apps can change what the left option key sends" (DECSET 1036 support).

## 2. tmux extended keys with iTerm2: is CSI u / modifyOtherKeys / kitty on out of the box? Can tmux tell C-S-l from C-l with defaults?

### Takeaway
Probably **yes for Ctrl+Shift keys with no iTerm2 change**, on tmux ≥3.5 and current iTerm2. tmux knows iTerm2 has `extkeys` and always asks the outer terminal for modifyOtherKeys mode 2. iTerm2's "Apps can change how keys are reported" (modifyOtherKeys) defaults to **on**. iTerm2's own "Report keys using CSI u" (libtickit) defaults to **off** and is not needed. One catch: iTerm2 sends the shifted letter in uppercase, so the binding must be `C-S-L`, not `C-S-l`. The older tmux wiki says iTerm2 "requires this option to be set in the profile". That text is out of date: the page itself says so, and a Dec 2024 user report found the option unnecessary.

### Cited Findings
- tmux 3.5 changelog: "Revamp extended keys support to more closely match xterm and support mode 2 as well as mode 1 ... changes tmux to **always request mode 2 from parent terminal** ... and adds an option (extended-keys-format)" — [tmux CHANGES](https://github.com/tmux/tmux/blob/master/CHANGES) [fetched raw]
- tmux 3.5a: "Fix so that keys with Shift are represented correctly with extended keys." 3.3: "Add an 'always' value for the 'extended-keys' option; if set then tmux will forward extended keys to applications even if they do not request them." — same [fetched]
- tmux's built-in terminal table lists iTerm2 with `extkeys` (along with cstyle, hyperlinks, margins, osc7, ...) — [tmux tty-features.c](https://github.com/tmux/tmux/blob/master/tty-features.c) [fetched raw]
- tmux 3.8a man page, `extended-keys [on | off | always]`: "the equivalent of the modifyOtherKeys xterm(1) resource ... When set to on, the program inside the pane can request ... mode 1 ... or mode 2 ... When set to always ... mode 1 will be forced ... **tmux will always request extended keys itself if the terminal supports them.**" — [local `man tmux`, 3.8a]
- `extended-keys-format [csi-u | xterm]`: "C-S-a will be reported as '^[[27;6;65~' when set to xterm, and as '^[[65;6u' when set to csi-u." This controls only what tmux sends **to programs in panes**, not what it accepts from iTerm2 — [local `man tmux`]
- iTerm2 defaults in source: `KEY_ALLOW_MODIFY_OTHER_KEYS: @YES` ("Whether to enable modifyOtherKeys mode") and `KEY_USE_LIBTICKIT_PROTOCOL: @NO` ("Whether to use libtickit keyboard protocol", the "Report keys using CSI u" box) — [iTermProfilePreferences.m](https://github.com/gnachman/iTerm2/blob/master/sources/Settings/iTermProfilePreferences.m) [fetched]
- The checkbox is labeled "Apps can change how keys are reported", tooltip: "This setting affects the older xterm control sequence (CSI > Pp m), not the Kitty control sequence related to CSI > flags u." — [ProfilesKeysPages.swift](https://github.com/gnachman/iTerm2/blob/master/sources/Settings/Pages/ProfilesKeysPages.swift) [fetched]
- iTerm2 handles XTMODKEYS (`CSI > Ps ; Pv m`) in its parser. Comment: "We never encode keys with the Kitty keyboard protocol for a tmux pane ... A tmux [client] that negotiates properly gets no reply and falls back to modifyOtherKeys." — [VT100Terminal.m](https://github.com/gnachman/iTerm2/blob/master/sources/VT100/VT100Terminal.m) [fetched]
- iTerm2 docs: "Report keys using CSI u ... This is not recommended"; "CSI u mode is no longer recommended. Applications should implement the Kitty keyboard protocol instead." — [Profiles > Keys](https://iterm2.com/documentation-preferences-profiles-keys.html), [CSI u page](https://iterm2.com/documentation-csiu.html) [both fetched]
- tmux wiki: extended keys need terminal support ("xterm(1), mintty and iTerm2 currently support this"), `set -s extended-keys on`, and `set -as terminal-features 'xterm*:extkeys'` if not detected. It says "iTerm2 requires this option to be set in the profile" (a screenshot named iterm2_csi_u.png) **but** also "as of tmux 3.5 ... this document is out of date". Tests: `tmux bind -n TheKey lsk`; `cat` to see bytes — [tmux wiki: Modifier Keys](https://github.com/tmux/tmux/wiki/Modifier-Keys) [fetched]
- tmux-users thread (Dec 2024 to Jan 2025): Nicholas Marriott, tmux maintainer: "You need to bind C-h and C-S-H rather than C-h and C-S-h (it is what iTerm2 sends, not tmux)." The user confirmed this worked. He later wrote "As far as I can tell, I don't need to enable 'Report modifiers using CSI u' in iTerm2 profile settings". Nobody replied to that — [tmux-users: macOS + iTerm2: binding C-h and C-S-h](https://groups.google.com/g/tmux-users/c/xL3C1ym79gs) [fetched]
- iTerm2 bug: CSI u turned on from the GUI and turned on by escape sequence encode some keys differently (e.g. Ctrl-C) — [iTerm2 issue 10366](https://gitlab.com/gnachman/iterm2/-/issues/10366) [snippet]
- tmux 3.8a accepts `C-S-L` and `C-S-l` as **separate** root bindings (`list-keys -T root` shows both) — [local test with `tmux -L probe2 -f /dev/null`]

### Inferences
- A setup in `~/.tmux.conf` only that should work for a Ctrl+Shift key (needs a live check):
  `bind -n C-S-L run-shell '<save-scrollback command>'`. `set -s extended-keys on` is only needed so programs **inside** panes also get extended keys. tmux's own bindings depend on tmux asking iTerm2 for mode 2, which it does whenever `extkeys` is detected.
- Bind `C-S-L` (uppercase), per the maintainer. Binding both `C-S-L` and `C-S-l` costs nothing and covers either encoding.
- If tmux does not detect iTerm2 (e.g. TERM is overridden, or an old iTerm2 such as 3.4.8 does not answer XTVERSION), add `set -as terminal-features 'xterm*:extkeys'`.
- If extended keys are not active, C-S-l reaches tmux as plain C-l (0x0C). The binding then either never fires or, if bound as `C-l`, steals clear-screen. Verify first with `tmux bind -n C-S-L lsk` plus a key press.
- Kitty keyboard protocol: by iTerm2's own source comment, it is never used for tmux panes. tmux uses modifyOtherKeys. Kitty support does not matter here.

### Gaps
- No live test in iTerm2 3.5/3.6 that C-S-L reaches tmux 3.8a with factory profile settings. The evidence is source code plus one user report, not a direct test.
- Not confirmed whether iTerm2 **3.4.8** (installed here) honors XTMODKEYS by default. The "Allow modifyOtherKeys" default was read from current master only.

## 3. Can tmux ever see Cmd (macOS Command)?

### Takeaway
Not with iTerm2 defaults. Cmd combinations go to macOS and iTerm2 menus and are not sent to the pty. tmux has no key name for Super/Cmd, so even a terminal that reports Super gives tmux nothing to bind. A Cmd shortcut therefore means terminal-level mapping. In iTerm2 that is Keys > Key Bindings sending text or an escape sequence that a tmux binding then catches.

### Cited Findings
- Claude Code docs: "The `cmd` group is only detected in terminals that report the Super modifier, such as those supporting the Kitty keyboard protocol or xterm's `modifyOtherKeys` mode. Most terminals do not send it, so use `ctrl` or `meta` for bindings you want to work everywhere." — [Claude Code keybindings docs](https://code.claude.com/docs/en/keybindings) [fetched]
- The tmux wiki lists only `C-`, `M-`, `S-` modifier prefixes and xterm modifier values 2 (Shift), 3 (Meta), 5 (Ctrl) and their combinations; it does not mention Super/Cmd — [tmux wiki: Modifier Keys](https://github.com/tmux/tmux/wiki/Modifier-Keys) [fetched]
- iTerm2's modifyOtherKeys mapper computes CSI modifiers from shift, option (mask 2) and control. No Command bit appears in the excerpt read — [iTermModifyOtherKeysMapper.m](https://github.com/gnachman/iTerm2/blob/master/sources/Keyboard/iTermModifyOtherKeysMapper.m) [fetched; only grep excerpts were read]

### Inferences
- Confirmed in practice: no Cmd-key binding is possible from `~/.tmux.conf` alone. The standard workaround is an iTerm2 key mapping (Cmd+S → "Send Hex Code" / "Send Escape Sequence" for a key tmux binds, or "Send tmux command" in tmux -CC mode). That is iTerm2 configuration.

### Gaps
- I did not find a tmux man page sentence that explicitly says "Super is not supported". The claim rests on the absence of such a key name in the docs.

## 4. Conflicts: which M- / C-S- keys are taken by shells, vim, Claude Code? Risk of root bindings

### Takeaway
A root-table binding takes the key from **every** program in every pane, with no way to pass it through except a second binding. Shells already use `M-s`/`M-S` (zsh spell-word) and `M-l`/`M-L` (zsh/readline downcase-word). Claude Code uses Meta+P, Meta+O and Meta+T. `C-S-L` is the cleanest candidate: no shell or Claude Code default uses Ctrl+Shift+L, and without extended keys it cannot even be told apart from C-l.

### Cited Findings
- zsh emacs keymap defaults: `^[s` and `^[S` → `spell-word`; `^[l` and `^[L` → `down-case-word`; `^[k` / `^[K` → undefined — [local `zsh -f -c 'bindkey -e; bindkey ...'`]
- Claude Code CLI defaults: `chat:modelPicker` Meta+P, `chat:fastMode` Meta+O, `chat:thinkingToggle` Meta+T. Ctrl+L is `chat:clearInput` (redraw), Ctrl+S is `chat:stash`, Ctrl+B is "tmux prefix (press twice to send)", Ctrl+Shift+- is undo, and Ctrl+Shift+C / Cmd+C copy (fullscreen). Ctrl+Shift+L and Meta+S/L/K are not listed — [Claude Code keybindings docs](https://code.claude.com/docs/en/keybindings) [fetched]
- Baeldung-style tmux docs warn against binding commonly used shell keys in the root table, "as this will affect normal terminal usage" — [Baeldung: tmux keys](https://www.baeldung.com/linux/tmux-keys) [snippet]
- One tmux intro puts frequent commands on root-table Meta keys because they "keep them from interfering with typing" — [The Tmux Intro I Wish I Had Gotten (SimpleThread)](https://www.simplethread.com/the-tmux-intro-i-wish-i-had-gotten/) [snippet; blog]
- Root bindings catch keys before a nested tmux (e.g. over ssh) sees them — [mnjm blog: tmux fix for nested sessions](https://mnjm.github.io/linux/tmux-fix-for-nested-local-and-remote-sessions) [snippet; blog]
- "Shifted keys don't bind reliably ... Ctrl-Shift combinations also collapse to the plain Ctrl key" without extended keys — [Binding Keys in tmux (seanh, 2020)](https://seanh.github.io/2020/12/28/binding-keys-in-tmux/) [snippet; blog, predates tmux 3.5]

### Inferences
- **M-S** (if Option is made to send Esc+): it takes zsh spell-word, which few people use. It also takes the ESC-then-S sequence. A user who presses Esc then Shift+S within `escape-time` (e.g. in vim, Esc to normal mode then `S` to substitute the line) would trigger the save instead. That is a real risk for vim users, and tmux's 500 ms default `escape-time` makes it worse. Many configs lower it to 10-50 ms.
- **M-l**: takes downcase-word in zsh/bash/readline programs. Not a good choice.
- **C-S-L**: no default conflict found in zsh, readline or Claude Code. Vim and Neovim treat it like C-l unless they get extended keys; some Neovim configs map `<C-S-l>` themselves. Fallback risk: if extended keys fail, the binding simply never fires. A plain `C-l` binding would collide with clear-screen.
- Any root binding is global and invisible. Document it in the tmux status line or `list-keys` notes so the "stolen key" is discoverable.

### Gaps
- Did not check vim/Neovim default maps for `<M-S>` / `<C-S-L>` in detail (Neovim has few Meta defaults). Did not check bash's readline Meta-S: the `bind -p` grep returned nothing in the non-interactive shell.

## 5. What do experienced users recommend: prefix binding, root M-key, or terminal-level mapping?

### Takeaway
For a rarely used action such as "save scrollback", the usual advice is a **prefix binding** (e.g. `bind S ...` → `C-b S`). It needs no terminal setup, works in every terminal and over ssh, and takes no key from programs. Root-table Meta bindings are common for **frequent** navigation (pane and window switching), and they assume Option is set to Esc+. A terminal-level mapping is the only way to get a Cmd shortcut.

### Cited Findings
- The tmux FAQ and wiki put most user bindings behind the prefix. The Modifier Keys page explains root/extended keys as something that needs terminal support and setup — [tmux wiki: Modifier Keys](https://github.com/tmux/tmux/wiki/Modifier-Keys) [fetched]; [tmux FAQ](https://github.com/tmux/tmux/wiki/FAQ) [snippet only]
- Blogs commonly use root Meta keys for high-frequency actions and keep less-used commands behind the prefix or in a custom key table — [SimpleThread tmux intro](https://www.simplethread.com/the-tmux-intro-i-wish-i-had-gotten/) [snippet]; [xtmux keys doc](https://cdn.jsdelivr.net/npm/@jaggerxtrm/xtmux@0.2.5/docs/keys.md) [snippet]
- Users with Ctrl+Shift bindings in tmux on iTerm2 report success with `extended-keys` and correct uppercase naming — [tmux-users thread](https://groups.google.com/g/tmux-users/c/xL3C1ym79gs) [fetched]

### Inferences — comparison for this use case

| Approach | Config touched | Keystrokes | Works with iTerm2 defaults? | Steals keys? | Portable (other terminals, ssh) |
|---|---|---|---|---|---|
| Prefix: `bind S run-shell '...'` | ~/.tmux.conf only | 2 (C-b, S) | Yes, certain | No (`S` after prefix is free by default; default `C-b s` is choose-tree, lowercase) | Yes |
| Root Ctrl+Shift: `bind -n C-S-L run-shell '...'` | ~/.tmux.conf only (maybe `terminal-features` extkeys) | 1 chord | Likely on current iTerm2 + tmux ≥3.5 (modifyOtherKeys on by default); **not verified live**; unknown on installed 3.4.8 | Only C-S-L, which nothing found uses | Depends on each terminal's extended-key support |
| Root Meta: `bind -n M-S run-shell '...'` | iTerm2 profile (Option → Esc+), or the untested DECSET 1036 override | 1 chord | **No**: Option sends composed characters by default | zsh spell-word; Esc-then-S in vim within escape-time | Works in most Linux terminals (Alt already sends ESC) |
| iTerm2 key mapping (Cmd+S → send keys or a tmux command) | iTerm2 profile or Keys settings | 1 chord, Cmd available | N/A, it is the config | No | iTerm2 only |

- Recommendation from the evidence: put the **prefix binding** in place as the baseline, since it is certain. Add `bind -n C-S-L` as the one-key option. Verify it once with `tmux bind -n C-S-L lsk` (then press Ctrl+Shift+L). If it works, no iTerm2 change is needed. Avoid M- keys unless the user already uses Option as Esc+.
- Updating iTerm2 from 3.4.8 to 3.6.x is a cheap first check. The modifyOtherKeys defaults verified in source belong to recent releases.

### Gaps
- No primary-source "official recommendation" between prefix and root bindings was found. The preference stated above is drawn from docs structure and blog snippets.
- The tmux FAQ page was not fetched in full.
