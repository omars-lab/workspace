# Backlog

Open work for this workspace (shell setup, scripts, Claude Code settings), highest value for the
effort first. Each line says what it waits on. Finished work moves to `docs/tasks/done.md`.

- **Move the Mac Studio's two workspace clones to this repo.** Their `origin` still points at the
  old private repo, now archived, so their next push fails. Re-clone, or set the new `origin` and
  fetch, after checking each clone for uncommitted work. Waits on hands on the Studio.
- **Install `lametric` on the Mac Studio** (`uv tool install --editable` in a claude-clock clone).
  The hooks in `.claude/settings.json` call it, and without it they fail quietly there.
- **Tenet "ask only when it is hard to undo"** is open as pull request #11; the main checkout
  still has uncommitted edits to `.claude/settings.json` and the open-link skill.
