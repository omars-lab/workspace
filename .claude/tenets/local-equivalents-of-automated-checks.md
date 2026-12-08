# Local equivalents of automated checks


When a repo has CI or hooks, each check has a `make` target that runs the same command, and CI
calls the target rather than duplicating the command. If a check passes locally and fails
remotely, fix the drift, not the symptom.
