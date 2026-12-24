# iTerm2 key binding as code (Cmd+Shift+L -> send 0x02 0x53)

Sources key. "fetched" means the full page or file was read. "source" means the file came from the iTerm2 GitHub repo (gnachman/iTerm2): either the `v3.4.8` tag (downloaded raw) or `master` as of 2026-12-16 (sparse clone). No claim below rests on a search snippet alone.

**Most important finding: the running iTerm2 is 3.4.8, not 3.5/3.6.** This was checked on the machine. `/Applications/iTerm.app/Contents/Info.plist` has CFBundleShortVersionString = 3.4.8. The running helper is `~/Library/Application Support/iTerm2/iTermServer-3.4.8`. Several newer features below (Parent GUID, Rewritable, a GlobalKeyMap observer, Escaping/Version fields) do not exist in 3.4.8. Each finding says which version it applies to.

Other local checks (read-only):
- `EnableAPIServer` = 1, so the Python API is already on.
- `LoadPrefsFromCustomFolder` is not set.
- `Default Bookmark Guid` = 3518B63B-E25F-4EE0-8D35-8D109DADD537. This is `New Bookmarks:0`.
- The Default profile's map uses only the 2-part key form (e.g. `0x37-0x40000` → Action 11, Text `0x1f`).
- GlobalKeyMap has one 3-part key: `0xd-0x20000-0x24` (Shift+Return → Action 12, Text `\n`). It also carries extra fields `Version=1, Keycode=13, Modifiers=131072`. 3.4.8 does not read those fields. Inference: an add-on or a newer build wrote them.

## Key mapping data format

### Takeaway
Each binding is one entry in a dictionary: the key is `"0x<char>-0x<modifier flags>[-0x<keycode>]"`, and the value is `{Action: <int>, Text: <string>}`. Use Action 11 (Send Hex Codes) with Text `"0x02 0x53"`. For Cmd+Shift+L, the key is `0x4c-0x120000` (inference on the character; see below). Add `-0x25` for the keycode form.

### Cited Findings
- Action enum. The numbers are the same in 3.4.8 and master:
  - 10 = KEY_ACTION_ESCAPE_SEQUENCE (sends Esc + text)
  - 11 = KEY_ACTION_HEX_CODE
  - 12 = KEY_ACTION_TEXT
  - 13 = IGNORE
  - 38 = KEY_ACTION_VIM_TEXT ("Send text with vim special chars")
  - 65 = SEND_TMUX_COMMAND (tmux -CC only)
  - 66 = SEQUENCE
  - Master adds actions up to 78.
  - Sources: [master iTermKeyBindingAction.h](https://github.com/gnachman/iTerm2/blob/master/sources/Keyboard/iTermKeyBindingAction.h) (source); [v3.4.8 iTermKeyBindingAction.h](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermKeyBindingAction.h) (source).
- Field names in the value dictionary:
  - 3.4.8 reads only `Action`, `Text` and `Label` (`iTermKeyBindingDictionaryKeyAction = @"Action"`, `...Parameter = @"Text"`, `...Label = @"Label"`) — [v3.4.8 iTermKeyBindingAction.m](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermKeyBindingAction.m) (source).
  - Master adds `Version`, `Escaping` and `ApplyMode`. The `Escaping` enum is: 0 none, 1 compatibility (n, e, a, t only; the behaviour before 3.4.5beta2), 2 common, 3 vim, 4 vim+compat. ApplyMode 0 = current session — [master iTermKeyBindingAction.h](https://github.com/gnachman/iTerm2/blob/master/sources/Keyboard/iTermKeyBindingAction.h) (source).
- Hex Text parsing in 3.4.8 (`dataForHexCodes`):
  - It splits on single spaces.
  - It calls `strtol(part, …, 16)` on each part and appends one byte.
  - `"0x02 0x53"` therefore sends bytes 0x02 0x53. `strtol` base 16 accepts the `0x` prefix.
  - Source: [v3.4.8 PTYSession.m](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/PTYSession.m) (source, lines ~9536-9557).
  - The existing Default map has the same shape, e.g. `0x32-0x40000 = {Action=11; Text="0x00"}` (local plist).
- Send Text (Action 12) in 3.4.8 expands only `\n \e \a \t` — [v3.4.8 PTYSession.m sendText](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/PTYSession.m) (source). Hex (Action 11) is the clean way to send C-b (0x02).
- Key string formats:
  - 3.4.8 parses `"%x-%llx-%x"` (char-mods-keycode) first, then falls back to `"%x-%x"` (char-mods) — [v3.4.8 iTermKeystroke.m initWithString](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermKeystroke.m) (source).
  - Lookup tries the exact serialized form, then the 2-part legacy form, then scans all keys comparing legacy forms (same source, `keyInBindingDictionary:`). A 2-part key therefore matches no matter what keycode the event has.
  - Master documents 4 forms: `0xchar-0xmods`, `0xchar-0xmods-0xkeycode`, `0xchar-0xmods-0xkeycode-0x1` (versioned; written by new builds) and `:0xchar:0xmods` (tmux) — [master iTermKeystroke.m](https://github.com/gnachman/iTerm2/blob/master/sources/Keyboard/iTermKeystroke.m) (source).
- Character: `iTermKeystroke withEvent:` uses `[event charactersIgnoringModifiers]` — [v3.4.8 iTermKeystroke.m](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermKeystroke.m) (source).
- Modifier masks kept: Option | Control | Shift | Command | NumericPad (v3.4.8 iTermKeystroke.m, source). Arrow keys always get NumericPad added. This is why the local arrow bindings carry 0x200000, e.g. `0xf700-0x220000` = Up + NumPad + Shift.
- NSEventModifierFlags values (Apple constants, cross-checked against the local plist):
  - Shift = 0x20000. `0xf704-0x20000` is Shift+F1 in the local map.
  - Control = 0x40000. `0x32-0x40000` = Ctrl+2 → 0x00.
  - Option = 0x80000.
  - Command = 0x100000.
  - NumericPad = 0x200000.
  - Function = 0x800000.
  - Cmd+Shift = **0x120000**.

### Inferences
- Cmd+Shift+L key: Apple's `charactersIgnoringModifiers` keeps the effect of Shift, so the character should be `L` = 0x4c. The key is then `0x4c-0x120000` (or `0x4c-0x120000-0x25`; kVK_ANSI_L = 0x25).
  - Not verified on this machine.
  - Safest check: record it once in a scratch profile through the UI, or read back what iTerm wrote.
  - Or write both `0x4c-0x120000` and `0x6c-0x120000` (`l`). Two entries do no harm.
- The entry to write in 3.4.8 is: `"0x4c-0x120000": {"Action": 11, "Text": "0x02 0x53"}`. Optional: `"Label": "tmux save scrollback"`.

### Gaps
- Cmd+Shift+L may also be a menu key equivalent in iTerm 3.4.8. I did not check whether profile key mappings take priority over menu shortcuts.
- The `0x4c` vs `0x6c` question was not tested on a live event.

## Dynamic Profiles

### Takeaway
They hot-reload and need no restart. But a dynamic profile's "Keyboard Map" **replaces** the parent's whole map; it does not merge. A dynamic profile also cannot change an existing profile. To use one, copy all 52 existing entries plus the new one into the file. Then make the dynamic profile the default (allowed), or pick it by hand.

### Cited Findings
- Location and loading:
  - Files go in `~/Library/Application Support/iTerm2/DynamicProfiles` (created at startup).
  - Format: Apple plist (JSON, XML or binary). Any file extension works.
  - The top-level `"Profiles"` array holds dictionaries; each needs `Name` and `Guid`.
  - iTerm2 watches the folder: "Changes are picked up immediately", and any change reloads all files.
  - A malformed file means no changes are processed.
  - Files load in alphabetical order; a parent must load before its children.
  - A Guid that clashes with a non-dynamic profile is ignored.
  - Source: [Dynamic Profiles docs](https://iterm2.com/documentation-dynamic-profiles.html) (fetched).
- `Dynamic Profile Parent Name`: if no profile has that name, the default profile is used. `Dynamic Profile Parent GUID` exists only from **3.4.9** and wins over Name. `"Rewritable": true` (newer) writes UI edits back to the file — [docs](https://iterm2.com/documentation-dynamic-profiles.html) (fetched). Rewritable is not in v3.4.8 iTermDynamicProfileManager.m (grep found nothing; source). On 3.4.8, use Parent Name ("Default").
- Merge is shallow, top-level only. `profileByMergingProfile:intoProfile:` copies each parent key unless the child has that key; a child key is taken whole. The code is the same in 3.4.8 ([v3.4.8 iTermDynamicProfileManager.m](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermDynamicProfileManager.m), lines 467-478, source) and master ([master](https://github.com/gnachman/iTerm2/blob/master/sources/Settings/Profiles/iTermDynamicProfileManager.m), source). **A child "Keyboard Map" with 1 entry gives a profile with only 1 binding.** The parent's 52 are lost in that profile.
- Without a parent key, the prototype is `[[ProfileModel sharedInstance] defaultBookmark]` (master source, `prototypeForDynamicProfile:`).
- `addDynamicProfile` removes the inherited `Default Bookmark` key ("issue 4115 … can cause a dynamic profile to become the default profile!"), so inheritance alone does not make it default. Source: both versions (source).
- `ProfileModel setDefaultByGuid:` has no dynamic-profile check (master ProfileModel.m, source). Settings → Profiles "Set as Default", Python `async_make_default()`, and writing `Default Bookmark Guid` can therefore point the default at the dynamic profile.
- Master migrates/repairs dynamic-profile keyboard maps. On macOS 15+ it offers to remove deprecated mappings that clash with window-tiling keys, and it removes a non-dictionary Keyboard Map with an error (master source).

### Inferences
- A dynamic profile cannot edit the existing "Default" profile in place. Same Guid → ignored; different Guid → new profile.
- Working pattern on 3.4.8:
  1. Generate the dynamic profile from the live Default map, plus the new key (script reads `New Bookmarks:0:Keyboard Map` via plutil/PlistBuddy).
  2. Set `Dynamic Profile Parent Name: "Default"`.
  3. Make it default once, via API `async_make_default` or Settings.
- Drawback: later UI edits to Default's keys do not flow into the copy. If the file is deleted while it is the default, iTerm falls back to another default (fallback not traced in code).
- Existing open sessions keep their profile. Only new sessions, or sessions switched to the profile ("Edit Session"/Change Profile), use it.

### Gaps
- I found no doc or issue thread that states the replace behaviour; it comes from source only.
- I did not check what iTerm does when the default profile is a dynamic profile whose file then disappears.

## GlobalKeyMap via `defaults write` / PlistBuddy

### Takeaway
On 3.4.8 the global map is read once and kept in memory. A `defaults write` while iTerm runs is saved, but **takes effect only after an iTerm restart**. Master (3.5/3.6-era) watches the key and should apply it live. Editing `New Bookmarks` (profile maps) externally while iTerm runs is unsafe: iTerm keeps profiles in memory and writes the whole array back.

### Cited Findings
- 3.4.8, `+globalKeyMap`:
  - It loads `GlobalKeyMap` from NSUserDefaults into the static `gGlobalKeyMapping` the first time it is used.
  - Nothing reloads it, except `setGlobalKeyMap:` (UI edits), which also writes the key back.
  - A UI edit to the global map after an external write therefore writes the cached copy plus the edit. That discards the external change.
  - Source: [v3.4.8 iTermKeyMappings.m](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermKeyMappings.m) (source, lines 244-266).
- Master `ensureGlobalKeyMapInitialized` registers an `iTermUserDefaultsObserver` on `GlobalKeyMap`. When the key changes it reloads and posts `kKeyBindingsChangedNotification` — [master iTermKeyMappings.m](https://github.com/gnachman/iTerm2/blob/master/sources/Keyboard/iTermKeyMappings.m) (source). I did not find which release added this.
- GlobalKeyMap entries use the same key/value format as profile maps. The local entry `0xd-0x20000-0x24 = {Action=12; Text="\n"}` shows this.

### Inferences
- `defaults write com.googlecode.iterm2 GlobalKeyMap -dict-add '0x4c-0x120000' '{Action=11;Text="0x02 0x53";}'` adds without removing the existing entry. `-dict-add` merges top-level keys of a dict default. Writing through `defaults` goes via cfprefsd, so it is safe while iTerm runs, but 3.4.8 ignores it until restart.
- Do not edit the plist file directly (PlistBuddy on `~/Library/Preferences/com.googlecode.iterm2.plist`) while iTerm runs. cfprefsd caches the file and can overwrite or ignore a direct edit. If you use PlistBuddy, run `killall cfprefsd` afterwards. Use `defaults` instead.
- On master/3.5+, the observer is a KVO-style watch on user defaults. That probably fires for changes from other processes through cfprefsd. Not tested.
- Global vs profile priority: a profile mapping for the same keystroke wins over the global one. The UI warns about this (`haveGlobalKeyMappingForKeystroke` is used in ProfilesKeysPreferencesViewController, master source). Inference: global mappings apply to every profile, which suits a tmux key.

### Gaps
- No primary source found on whether iTerm rewrites all prefs on quit. Code shows it writes only the keys it changes (GlobalKeyMap on edit; New Bookmarks on any profile change).

## "Load settings from a custom folder or URL"

### Takeaway
iTerm can read its whole settings file from a folder (for example a git checkout) at launch, and save back Manually (default), Automatically, or When Quitting. It is all-or-nothing: the whole prefs file, not one key. That is too much for a one-shortcut change.

### Cited Findings
- Behaviour, per the docs:
  - "If enabled, iTerm2 will load its settings from the specified folder or URL."
  - The folder also syncs snippets, global notes and session icon customizations.
  - The first sync asks for consent; conflicts between machines prompt you to choose.
  - Save modes: Automatically (written as you change), Manually (default; "Save Now"), When Quitting.
  - Source: [General preferences docs](https://iterm2.com/documentation-preferences-general.html) (fetched).
- Pref keys:
  - `LoadPrefsFromCustomFolder` (bool) and `PrefsCustomFolder` (path or URL; `~` allowed) — [master iTermPreferences.m/.h](https://github.com/gnachman/iTerm2/blob/master/sources/Settings/iTermPreferences.h) (source).
  - Advanced settings `NoSyncNeverRemindPrefsChangesLostForFile` / `...ForUrl` suppress the "changes will be lost" warning (master iTermAdvancedSettingsModel.m, source).
  - The file in the folder is `com.googlecode.iterm2.plist`. Inference from common use; the fetched docs do not name it.

### Inferences
- Settings are read from the folder at launch, so a change needs an iTerm restart. A URL source is read-only.
- Pitfall for git: the saved plist is a whole-app dump (window frames, NoSync* state, all profiles). The diffs are noisy, and "Automatically" makes commits churn.

### Gaps
- I did not confirm the exact file name or binary-vs-XML format from a primary source.

## Python API

### Takeaway
This is the only way to change the existing Default profile's map **live and saved, with no restart, on 3.4.8**. Read `profile.key_mappings` (or `PartialProfile.async_get_default`), add one entry, then call `await profile.async_set_key_mappings(new_map)`. The server writes it through ProfileModel, so it is saved to `New Bookmarks`. The API server is already enabled here. The script needs Python with the `iterm2` package, and a cookie.

### Cited Findings
- 3.4.8 Python library:
  - `LocalWriteOnlyProfile.set_key_mappings(value: Dict[str,str])` (line 813).
  - `WriteOnlyProfile.async_set_key_mappings` (line 1749).
  - `Profile.key_mappings` getter (line 2818).
  - `Profile.async_get_default` (line 1963) and `PartialProfile.async_get_default`.
  - Source: [v3.4.8 profile.py](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/api/library/python/iterm2/iterm2/profile.py) (source).
  - Master keeps `set_key_mappings` / `async_set_key_mappings`, which set the property `"Keyboard Map"` (master profile.py, source).
- Server side, 3.4.8 `SetProfileProperty`: calls `[iTermProfilePreferences setObject:… inProfile:… model:[ProfileModel sharedInstance]]` per GUID. This is the same path the Settings UI uses, so the change is live and saved — [v3.4.8 iTermAPIHelper.m](https://raw.githubusercontent.com/gnachman/iTerm2/v3.4.8/sources/iTermAPIHelper.m) (source, ~line 2054).
- Server side, 3.4.8 `SetPreference` (Python `iterm2.preferences.async_set_preference(connection, "GlobalKeyMap", {...})`): calls `[[NSUserDefaults standardUserDefaults] setObject:obj forKey:key]` with no cache refresh (same file, lines 3487-3508). On 3.4.8 it therefore has the same restart problem as `defaults write` (the global cache above).
- Authentication (3.4.0+):
  - A script started by iTerm gets `ITERM2_COOKIE` in its environment.
  - External programs request a cookie through AppleScript, gated by macOS Automation permission.
  - The "Allow all apps to connect" setting needs a root-owned file and admin rights.
  - Source: [Python API auth docs](https://iterm2.com/python-api-auth.html) (fetched).

### Inferences
- From a terminal, get the cookie with `osascript -e 'tell application "iTerm2" to request cookie and key for app named "keymap-apply"'`, then export `ITERM2_COOKIE` and `ITERM2_KEY`. This is how the iterm2 package's own `it2` helpers work. The exact AppleScript wording is from memory, not fetched; check it.
- Any Python 3 with `pip install iterm2` works. iTerm's bundled "Python Runtime" is needed only for scripts launched from the Scripts menu.
- Open sessions on Default should pick up the change. Profile-change notifications update sessions that have not diverged. Not tested.
- An apply script that is idempotent:
  1. Connect.
  2. `p = await iterm2.PartialProfile.async_get_default(conn)` (or `Profile.async_get_default`).
  3. Build `m = dict(p.key_mappings)` and set `m["0x4c-0x120000"] = {"Action": 11, "Text": "0x02 0x53"}`.
  4. Call `await p.async_set_key_mappings(m)`.

  The type hint says Dict[str,str], but the value stored is the dict. Check that dict values serialize, or pass what `key_mappings` returns.

### Gaps
- I did not test whether `async_set_key_mappings` accepts nested dict values on 3.4.8. The type hint suggests str→str, which may be a stale hint.

## Summary of options for this machine (iTerm2 3.4.8)

| Way | Live without restart | Keeps the 52 existing bindings | As code |
|---|---|---|---|
| Python API, Default profile `async_set_key_mappings` | yes | yes (read, then add) | yes: script plus a JSON entry |
| `defaults write … GlobalKeyMap -dict-add` | no on 3.4.8 (cached); likely yes on 3.5+ | yes (global, separate map) | yes, simplest |
| Dynamic profile | yes (hot reload) | only if all 52 are copied in (map replaces) | yes, but a second profile to make default |
| Custom prefs folder | no (read at launch) | yes | whole-file dump; noisy |

Inference: on 3.4.8, the Python API is the only no-restart way that keeps the existing bindings. GlobalKeyMap via `defaults` is simplest if one restart is acceptable later, or after upgrading to 3.5+.
