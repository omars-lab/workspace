# tmux side: save a pane's full scrollback to "<session start folder>/<folder basename>-log.log" with one key (tmux 3.8a, macOS)

Source legend. "Fetched" means the page or file was opened and read. "Snippet" means only a search-result summary was seen. "Local test" means the behaviour was run on this Mac with tmux 3.8a on a private socket (`tmux -L rtest -f /dev/null`), so the user's server was not touched. The local man page is `man tmux` for tmux 3.8a, read in full for the relevant sections. It has no URL, so it is cited as [man tmux 3.8a, local]. The online copy is at https://man7.org/linux/man-pages/man1/tmux.1.html, but it was not fetched and may be an older version.

## Which commands expand formats (#{session_path}, #{pane_id}), and since which versions?

### Takeaway
`run-shell`, `if-shell`, `display-message`, `save-buffer` and `load-buffer` expand formats in their command or path. `capture-pane` has no path argument, but its `-t` target accepts an expanded value when it sits inside a `run-shell` string. `save-buffer` has expanded formats in its path since tmux 2.8. `run-shell -c` has expanded them since 3.8.

### Cited Findings
- run-shell: "Before being executed, shell-command is expanded using the rules specified in the FORMATS section." Since 3.7, extra arguments can be used as `#{1}`, `#{2}`. — [man tmux 3.8a, local]; [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched: "Allow run-shell arguments after a shell command to be expanded as #{1}, #{2}", 3.7)
- 3.8: "Expand formats in run-shell -c like other start-directory flags". — [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched)
- 2.8: "Expand formats in load-buffer and save-buffer." — [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched). The 3.8a man page does not mention this for save-buffer. It says only: "Save the contents of the specified paste buffer to path. The -a option appends ... If path is '-', the contents are written to stdout." — [man tmux 3.8a, local]
- Local test: `capture-pane -J -S - -b histsave \; save-buffer -b histsave "#{session_path}/#{b:session_path}-sb.log" \; delete-buffer -b histsave` wrote the file under a folder named `weird a b'c"d$e;f`. The path was fully expanded and no shell was involved. — Local test
- if-shell expands formats "including those relevant to target-pane". display-message expands formats, "information is taken from target-pane if -t is given, otherwise the active pane". — [man tmux 3.8a, local]
- `#{b:...}` and `#{d:...}` (basename and dirname) were added in 2.2. — [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched); described in [man tmux 3.8a, local]

### Inferences
- There are two working designs. (A) `run-shell` with a shell redirect. (B) A pure tmux chain: `capture-pane -b NAME` then `save-buffer -b NAME <format path>` then `delete-buffer -b NAME`. B needs no shell quoting at all.
- Design B can overwrite another paste buffer only if the user already has a buffer with the same name. Use a distinctive name such as `-b scrollback-save`.

### Gaps
- I did not read save-buffer's source to see if it does strftime expansion or relative-path handling. A relative path would resolve against the client's working directory, so always use an absolute path built from `#{session_path}`.

## Safe quoting of #{session_path} (spaces, ', ", $), and the #{q:...} modifier

### Takeaway
Use `#{q:session_path}` with no surrounding quotes in a run-shell string. `q:` was added in 2.9. Combine it with basename as `#{q;b:session_path}`. The double-quoted form `"#{session_path}"` works with spaces but fails when the path contains `"` or `$`. A nested `#{q:#{b:...}}` does not quote.

### Cited Findings
- "'q:' will escape sh(1) special characters; with a 'h' suffix, escape hash characters (so '#' becomes '##'); or with 'a' escape tmux command arguments; with 's' use single quotes." Also: "Some variables such as pane_title and pane_path ... may contain arbitrary content including shell metacharacters. 'q:' should be used to escape these with commands passed to run-shell, if-shell, or pipe-pane." — [man tmux 3.8a, local]
- "Multiple modifiers may be separated with a semicolon (;)". — [man tmux 3.8a, local]
- 2.9: "Add q: format modifier to quote shell special characters". 3.2: "Add a flag (e) to the q: format modifier to double up #s". 3.8a's man page describes this as the `h` suffix. — [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched; the summarizer read the first 100k of 185k characters, which contained these entries)
- Local test, folder `weird a b'c"d$e;f`:
  - `#{q:session_path}` gave `/…/weird\ a\ b\'c\"d\$e\;f` (backslash-escaped).
  - `#{q;b:session_path}` and `#{b;q:session_path}` both gave `weird\ a\ b\'c\"d\$e\;f`.
  - `#{q:#{b:session_path}}` gave the unescaped `weird a b'c"d$e;f`, so the nested form does not quote.
  - `#{q:b:session_path}` (colon-chained) gave an empty string, so the file was saved as `-log.log`. — Local test
- Local test: `run-shell -t t 'tmux capture-pane -p -J -S - -t "#{pane_id}" > "#{session_path}/naive.log"'` did not create a file when the path held `"` and `$`. The quoted form `> #{q:session_path}/#{q;b:session_path}-log.log` did create `weird a b'c"d$e;f#g-log.log`, with `#` in the folder name too. — Local test

### Inferences
- The tested-safe binding, written for ~/.tmux.conf:
  ```
  bind-key S run-shell 'tmux capture-pane -p -J -S - -t "#{pane_id}" > #{q:session_path}/#{q;b:session_path}-log.log && tmux display-message "Saved #{b:session_path}-log.log"'
  ```
- In the confirmation text, `#{b:session_path}` is inside shell double quotes. A folder name with `"` or `$` would break only the message, not the save. The tmux-chained form below avoids even that.
- The no-shell alternative (design B), which needs no quoting:
  ```
  bind-key S capture-pane -J -S - -b scrollback-save \; save-buffer -b scrollback-save "#{session_path}/#{b:session_path}-log.log" \; delete-buffer -b scrollback-save \; display-message "Saved #{b:session_path}-log.log"
  ```
  The save part was tested through the CLI. The full binding was not tested with a real key press.
- The `#` in the run-shell output path was handled correctly without the `h` suffix. The expanded result is not expanded a second time.

### Gaps
- I did not test a session_path with a newline or a leading `-`. Both are unlikely.

## capture-pane flags: which give the most readable log?

### Takeaway
Use `-p -J -S -` (or `-J -S -` into a buffer). `-S -` starts at the beginning of history. `-E` defaults to the end of the visible pane when `-S -` is given, and plain `-E -` also means that end. `-J` joins wrapped lines and trims trailing blanks. Leave out `-e`, which adds colour escape codes, and `-N`, which keeps trailing spaces.

### Cited Findings
- "-S and -E specify the starting and ending line numbers, zero is the first line of the visible pane and negative numbers are lines in the history. '-' to -S is the start of the history and to -E the end of the visible pane. The default is to capture only the visible contents of the pane." — [man tmux 3.8a, local]
- "-e ... output includes escape sequences for text and background attributes. -C also escapes non-printable characters as octal \xxx. -T ignores trailing positions that do not contain a character. -N preserves trailing spaces at each line's end and -J preserves trailing spaces and joins any wrapped lines; -J implies -T." Also: "-a ... the alternate screen is used, and the history is not accessible." — [man tmux 3.8a, local]
- Version notes: -N was added in 3.1. -T was added in 3.4, together with "Restore the previous behaviour by making it default to off unless -J is used." Underscore styles in -e arrived in 3.3. — [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched)
- Local test, 300 lines of about 110 characters each, in an 80-column pane: without -J the file had 606 lines (each line split in two). With -J it had 305. With `-e -J` it had 305 lines plus escape codes. — Local test
- tmux-logging's own save-history script uses `tmux capture-pane -J -S "-${history_limit}" -p > "${file}"`. It then strips trailing empty lines (`local temp=$(cat $file); printf '%s\n' "$temp" > "$file"`). — [save_complete_history.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/save_complete_history.sh) and [shared.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/shared.sh) (fetched via curl)

### Inferences
- `-p` + shell redirect and buffer + `save-buffer` give the same text. `-p` needs a shell, while the buffer route leaves a buffer behind unless it is deleted.
- The capture includes the empty rows below the cursor in the visible screen, so the file may end in blank lines. tmux-logging trims them. A hand-written binding could trim them by piping through `sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'`, but this is cosmetic.
- When a full-screen app such as vim or less is running in the alternate screen, the normal capture still returns the main screen plus history. That is what a log wants.
- A capture holds at most `history-limit` lines (100000 here) plus the visible screen. Older output is already lost.

### Gaps
- I did not measure how long a 100000-line capture takes. It is expected to take well under a second.

## Does run-shell's inner capture-pane target the pane where the key was pressed? Is -t needed?

### Takeaway
The formats in the run-shell string (`#{pane_id}`, `#{session_path}`) are expanded for the pane where the key was pressed. The inner `tmux capture-pane` is a new client process, though. Without `-t` it picks a target by tmux's "best choice" rules. Keep `-t "#{pane_id}"`. `%N` pane IDs contain no shell metacharacters, so quoting them is optional.

### Cited Findings
- run-shell: "If -C is not given, any output to stdout is displayed in view mode (in the pane specified by -t or the current pane if omitted)". — [man tmux 3.8a, local]
- "If a target is not explicitly qualified ... tmux will pick what seems to be the best choice available." Pane IDs are "unique and are unchanged for the life of the session, window or pane", and "the pane ID is passed to the child process of the pane in the TMUX_PANE environment variable." — [man tmux 3.8a, local]
- tmux-logging runs `capture-pane` without `-t`, relying on the default target. — [save_complete_history.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/save_complete_history.sh) (fetched)
- The binding uses `-p` with a redirect, so stdout is empty and no view-mode pane opens. On failure, run-shell "also displays the exit status". — [man tmux 3.8a, local]

### Inferences
- The run-shell job does not run inside the pane, so `TMUX_PANE` is not the reliable source. Passing the expanded `#{pane_id}` is the robust choice. It matters most with more than one client attached, or a key pressed from a mouse binding.
- `run-shell` without `-b` blocks the command queue until the shell exits. A `\; display-message` chained after it in the binding therefore runs after the file is written.

### Gaps
- I could not simulate a real key press, because no client was attached on the test socket. I did not test the no-`-t` behaviour across several clients.

## Showing a confirmation after saving

### Takeaway
Either append `&& tmux display-message "Saved …"` inside the shell, which shows only on success, or chain `\; display-message "…"` in the binding. display-message has `-d <ms>` (since 3.2) to set how long the message shows.

### Cited Findings
- "display-message [-aCIjlNpv] [-c target-client] [-d delay] [-t target-pane] [message] ... displayed in the target-client status line for up to delay milliseconds. If delay is not given, the display-time option is used; a delay of zero waits for a key press. -N ignores key presses". — [man tmux 3.8a, local]
- 3.2: "Add a -d option to display-message to set delay." — [tmux CHANGES](https://raw.githubusercontent.com/tmux/tmux/master/CHANGES) (fetched)
- tmux-logging shows its message for 5 seconds by temporarily changing the global `display-time` option and then restoring it. That workaround predates `-d`. — [shared.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/shared.sh) (fetched via curl)
- Local test: from a shell, `tmux bind S run-shell '…' \; display-message '…'` bound only the run-shell part, as `list-keys` showed. The shell's `\;` split the command into two separate tmux commands. Inside ~/.tmux.conf, `\;` chains both commands into the binding. — Local test

### Inferences
- A good message shows the full path: `display-message -d 3000 "Saved #{session_path}/#{b:session_path}-log.log"`. Using display-message's own expansion (the tmux chain, not the shell) avoids quoting problems in the message.

### Gaps
- none

## Binding practice: prefix table or root table (-n), conventions, and clash risk

### Takeaway
Use the prefix table (`bind-key S …`). Root-table (`-n`) keys fire on every press, without the prefix, and steal that key from every program in the pane. Popular snippets bind save-history to prefix + P or prefix + S. tmux-logging takes prefix + P and prefix + M-P, so if that plugin may ever be installed, avoid P. Of the free keys (S, P, H, Y), S matches the "save" idea and is the most common in snippets.

### Cited Findings
- tmux-logging default keys: `P` (logging toggle), `M-p` (screen capture), `M-P` (save complete history), `M-c` (clear history). All are prefix-table and can be changed with `@logging_key`, `@screen-capture-key`, `@save-complete-history-key`, `@clear-history-key`. — [variables.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/variables.sh), [logging.tmux](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/logging.tmux) (fetched via curl)
- A gist binds `P` to a command-prompt that runs `capture-pane -S -999999` + `save-buffer` + `delete-buffer`, with default filename `~/tmux.history`. A guide binds `S` to capture into a buffer and save it to `~/tmux.log`. — [rhysd gist](https://gist.github.com/rhysd/8728783), [linuxhint](https://linuxhint.com/capture-tmux-pane-history/), [fosslinux](https://fosslinux.com/81224/capture-the-tmux-pane-history.htm) (snippets only)
- A 2025 blog post binds a copy-mode-vi key that saves from the cursor, with a timestamped filename in a prompt. — [devedge blog](https://devedge.github.io/2025/05/03/writing-tmux-scrollback-to-file) (snippet only)

### Inferences
- To check for clashes before binding, run `tmux list-keys -T prefix S` (and the same for P, H, Y). Empty output means the key is free.
- With `mouse on`, no extra mouse binding is needed for this feature.

### Gaps
- I did not survey large curated configs (gpakosz/.tmux, tmux-sensible) for which keys they take. tmux-sensible is known not to bind S, but this was not checked in this session.

## Established tools: tmux-logging "save complete history", pipe-pane, and plugin + TPM versus a hand-written binding

### Takeaway
tmux-logging (about 1.3k stars, last push May 2024, not archived, 38 open issues) has a ready "save complete history" key (prefix + M-P). It saves to `$HOME/tmux-history-<session>-<window>-<pane>-<timestamp>.log` by default. Its path and filename options pass through `tmux display-message -p`, so they accept formats. Setting `@save-complete-history-path '#{session_path}'` and `@save-complete-history-filename '#{b:session_path}-log.log'` should give the exact target name. This is an inference from the code and was not tested. The plugin brings TPM, four keys and a plugin that has not been maintained recently, for what is a one-line binding.

### Cited Findings
- README: the save-history key is "prefix + alt + shift + p". Defaults are in `$HOME`, as `tmux-history-#{session_name}-#{window_index}-#{pane_index}-%Y%m%dT%H%M%S.log`. Install through TPM (`set -g @plugin 'tmux-plugins/tmux-logging'`, then prefix + I) or by hand with `run-shell ~/clone/path/logging.tmux`. ansifilter is recommended on macOS for continuous logging. The README suggests raising history-limit. — [tmux-logging README](https://github.com/tmux-plugins/tmux-logging) (fetched)
- docs/configuration.md documents only `@logging-path`. — [configuration.md](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/docs/configuration.md) (fetched)
- Options in the code: `@save-complete-history-path` (default `$HOME`) and `@save-complete-history-filename` (default `tmux-history-${filename_suffix}`). The two are joined with `/`. The same pair exists for logging and screen capture. — [variables.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/variables.sh) (fetched via curl)
- `expand_tmux_format_path` runs `tmux display-message -p "${tmux_format_path}"`, runs `mkdir -p` on the folder, and returns the path. The capture is `tmux capture-pane -J -S "-${history_limit}" -p > "${file}"`, then a "History saved to …" message. — [shared.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/shared.sh), [save_complete_history.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/save_complete_history.sh) (fetched via curl)
- Repo metadata: pushed_at 2024-05-18, 1264 stars, 38 open issues, not archived. — [GitHub API repos/tmux-plugins/tmux-logging](https://api.github.com/repos/tmux-plugins/tmux-logging) (fetched via `gh api`)
- Continuous logging: the plugin's toggle uses `pipe-pane` and keeps the on/off state in a global `@<session>_<window>_<pane>` option. — [toggle_logging.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/toggle_logging.sh) (fetched via curl). The man page says `q:` should be used for commands passed to pipe-pane. — [man tmux 3.8a, local]
- Other tools seen only in search results: [sndv/tmux-logging](https://github.com/sndv/tmux-logging), a fork, and [seajaysec/tmux-chronicler](https://www.github.com/seajaysec/tmux-chronicler). Neither was opened.

### Inferences
- The plugin's display-message expansion also runs strftime (that is how `%Y%m%d` works), so a `%` in the folder name would be changed. It runs in the plugin's shell (`"${file}"` is double-quoted in bash), so `$` and `"` in the path are safe there. It has no `-t`, so it relies on the default target.
- Standard-practice verdict: tmux-logging is the best-known tool, but its default name and location (timestamped, in $HOME) do not match the goal. Reaching the goal needs two option overrides that are not documented. A single `bind-key` line in ~/.tmux.conf is the common way the tmux docs and many snippets do this job, and it adds no TPM, no extra keys and no unmaintained code. Pick the plugin only if continuous `pipe-pane` logging (prefix + P) is also wanted.
- Plugin costs: install TPM (a git clone plus a `run '~/.tmux/plugins/tpm/tpm'` line, and prefix + I), and four prefix keys taken (P, M-p, M-P, M-c).

### Gaps
- I did not test tmux-logging with `#{session_path}` in its options. I did not read its 38 open issues.

## Overwrite, append or timestamped file names: what do the tools do?

### Takeaway
Shell `>` and `save-buffer` overwrite. `save-buffer -a` and shell `>>` append. tmux-logging always puts a timestamp in the name, so each save is a new file. The goal's fixed name `<basename>-log.log` means each save replaces the last one with the full current history. That is safe, because each capture contains everything the earlier one had, unless the history has since been cleared or has rolled past history-limit.

### Cited Findings
- "save-buffer [-a] ... The -a option appends to rather than overwriting the file." — [man tmux 3.8a, local]
- tmux-logging default names end in `-%Y%m%dT%H%M%S.log` for logging, screen capture and history. — [variables.sh](https://raw.githubusercontent.com/tmux-plugins/tmux-logging/master/scripts/variables.sh) (fetched via curl)
- A gist's prompt binding offers a fixed default (`~/tmux.history`), and the user can change the name each time. — [rhysd gist](https://gist.github.com/rhysd/8728783) (snippet only)

### Inferences
- Appending would duplicate the whole history on each save, so it is the wrong choice for full-history captures. Overwrite is right for the fixed-name goal.
- Data-loss risk with overwrite: if the user cleared the history (`clear-history`, or the plugin's M-c) or more than 100000 lines rolled off since the last save, an overwrite drops text that only the old file held. A timestamped name, such as `#{b:session_path}-log-$(date +%Y%m%dT%H%M%S).log`, or a backup of the old file before writing, avoids that.
- Two panes in one session share one session_path and so one file name. A save from pane 2 overwrites pane 1's log. If that matters, add `#{pane_index}` or `#{window_index}` to the name.

### Gaps
- none
