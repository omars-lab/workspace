# Checkpoint before trying new things


Before a change that could lose work — a rewrite, a risky refactor, swapping out a working approach
for a new one — commit the current good state first, so there is a clean point to return to. If the
repo is not yet a git repo, `git init` and make that first checkpoint before experimenting. Keep
generated or sensitive artifacts (extracted content, build output, virtualenvs) gitignored so a
checkpoint never commits them. A checkpoint is cheap; re-deriving lost work is not.
