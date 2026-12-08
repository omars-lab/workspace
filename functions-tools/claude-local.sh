#!/bin/bash
# claude-local: Claude Code on the local model, with the setup we last decided on.
# The setup lives in .claude/skills/claude-studio-launch/current-setup.json; the lmstudio-tuning
# skill changes it when a decision lands. `claude-local --check` checks without launching.
# ~/.claude/skills links to this repo's .claude/skills, so this follows the checked-out main.
function claude-local() {
  "$HOME/.claude/skills/claude-studio-launch/scripts/claude-local.sh" "$@"
}
