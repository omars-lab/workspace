# Name background tasks after what they do


macOS shows a background task by the file name of the first program its launchd file starts, so
an agent that starts `uv`, `bash` or `node` shows up in Login Items as just "uv". Start a small
executable launcher instead, named `<project>-<what it does>` and kept in the owning skill's
`scripts/` folder, that `exec`s the real command. How, and an audit of every agent on the Mac:
`cron-manager:manage-background-items`. (Omar, 2026-11-14: "i want better names for background
daemons", after macOS said "uv" can run in the background.)
