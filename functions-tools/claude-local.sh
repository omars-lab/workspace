#!/bin/bash
# claude-local: Claude Code on a local model on the Studio, through the router.
# The script and its setups live in the claude-studio-launch skill (setups/<name>.json);
# current-setup.json names the decided one, and the lmstudio-tuning skill changes it when a
# decision lands. ~/.claude/skills links to this repo's .claude/skills, so this follows main.
#   claude-local            the decided setup
#   claude-local-qwen-3-6   Qwen 3.6 on LM Studio
#   claude-local-qwen-4     Qwen4 6-bit on oMLX (swaps the Studio over; Qwen 3.6 is unloaded)
# Each takes Claude Code's own arguments, and --check to check without launching.
function claude-local() {
  "$HOME/.claude/skills/claude-studio-launch/scripts/claude-local.sh" "$@"
}
function claude-local-qwen-3-6() {
  "$HOME/.claude/skills/claude-studio-launch/scripts/claude-local.sh" --setup qwen-3-6 "$@"
}
function claude-local-qwen-4() {
  "$HOME/.claude/skills/claude-studio-launch/scripts/claude-local.sh" --setup qwen-4 "$@"
}
