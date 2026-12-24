SHELL := /bin/bash
MAKEFILE_DIR := $(shell dirname $(realpath $(lastword $(MAKEFILE_LIST))))
CONDA_ENV := workspace
.PHONY: setup activate 

setup:
	(conda env list --json | jq ".envs.[]" | grep envs/ | xargs -n1 basename | grep -q ${CONDA_ENV}) \
		|| conda create -n "${CONDA_ENV}" python=3.12 pip -y

install: 
	conda run -n "${CONDA_ENV}" pip install -r ${MAKEFILE_DIR}/requirements.txt
	conda run -n "${CONDA_ENV}" pip install ipdb

activate:
	@ echo conda activate $$(basename ${PWD})

create-formula:
	# Please run `brew audit --new workspace` before submitting, thanks.
	# Editing /usr/local/Homebrew/Library/Taps/omars-lab/homebrew-tap/Formula/workspace.rb
	brew create --tap omars-lab/tap https://github.com/omars-lab/workspace/archive/refs/tags/v0.1.tar.gz

install-links:
	test -L ~/.zshrc || echo "Need to set zshrc"
	test -L ~/.bash_profile || echo "Need to set bash_profile"

brew-install:
	echo "Running Brew Install"
	
brew-test:
	echo "Running Brew Test"

# https://stackoverflow.com/questions/66603976/jq-handling-empty-strings-and-replacing-them-with-a-default-value
passwords:
	lpass ls | \
		egrep -o '\[id: (\d+)\]' | \
		egrep -o '\d+' | \
		xargs lpass show -j | \
		jq -r 'map(select(.name|contains("Yahoo")))|.[]|. as $$secret|([$$secret.name|ascii_upcase|gsub("[- ()]";"_"), ($$secret.note//""|select(. != "")//$$secret.password)]|"\(.[0])=\(.[1])")' > ~/.secrets/yahoo-password

# --- Secret scan and git hooks -------------------------------------------------------------
# The hooks in .githooks only call these targets, so a check is added here and nowhere else.
# After a fresh clone, run `make install-hooks` once. This repo's .claude/settings.json is also
# the machine-wide Claude settings file (~/.claude/settings.json links to it), so it has no
# session hook that switches the git hooks on: such a hook would run in every repo.

install-hooks: ## Switch on the committed git hooks in .githooks (run once after a clone)
	@.claude/hooks/ensure-git-hooks.sh

pre-commit: ## What the pre-commit hook runs: the shared secret scan of what is about to be committed
	@sh .githooks/secret-scan

pre-push: ## What the pre-push hook runs: nothing yet (this repo has no test suite)
	@echo "no tests yet: add the test command to the pre-push target"

secret-scan: ## Scan the whole git history for secrets (values are hidden in the output)
	@command -v gitleaks >/dev/null 2>&1 || { echo "gitleaks is not installed: brew install gitleaks"; exit 1; }
	@gitleaks git --redact --no-banner

.PHONY: install-hooks pre-commit pre-push secret-scan
