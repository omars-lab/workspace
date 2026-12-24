---
name: cloudflare-onboarding
description: Set a repo or a domain up on Cloudflare from scratch - a new Cloudflare account, adding a domain bought elsewhere (Namecheap) and moving its nameservers, making correctly scoped API tokens for Claude to deploy and manage DNS with, saving them into a dotenvx-encrypted .env (plaintext .env ignored, .env.encrypted committed, private key backed up in LastPass), and installing the commit hook and session-start check that keep it safe. Use when Omar buys a domain, starts a new Cloudflare account, says "move this domain to Cloudflare", "make Claude a Cloudflare token", "set up encrypted .env / dotenvx", "set up the secret hooks", or a new machine needs the repo's secrets. Do NOT use to fix one broken token in an existing setup (credential-walkthrough), to split config into LastPass fields (manage-secret-config), or to type, paste or read a secret yourself.
---

# Cloudflare onboarding

Claude never types, pastes, reads or prints a secret. Omar does those parts, in his own terminal
(not with `!`, which puts what he types into the conversation). Every check here prints names,
states and dates, never a value.

## Where a repo's secrets live

| File | What it is | In git? |
| --- | --- | --- |
| `.env` | the plaintext values every script reads | no, ignored |
| `.env.encrypted` | the same keys, every value `encrypted:…` | **yes**, committed |
| `.env.keys` | the private key that opens `.env.encrypted` | no, ignored; backed up in LastPass as `dotenvx/<repo>` |

A new machine needs one LastPass entry: pull the key, rebuild `.env` from the committed copy.
The commit hook refuses any `.env*` file holding a plaintext value, and refuses `.env.keys`
outright.

## The steps

```mermaid
flowchart TD
  A[1 Omar makes the Cloudflare account] --> B[2 Omar adds the domain; Cloudflare shows 2 nameservers]
  B --> C[3 Omar puts them in at Namecheap]
  C --> D[4 Claude installs the scripts and hooks in the repo]
  D --> E[5 Omar makes the tokens and saves each with make env-set]
  E --> F[6 Omar backs up the key: make env-keys-push]
  F --> G[7 Claude checks: cf-tokens, cf-zone, env-check, env-keys-status]
  G --> H{CI or Pages need them?}
  H -- yes --> I[8 Claude reports; Omar decides on --push]
  H -- no --> J[Commit]
  I --> J
  J -. after the 60-day lock .-> K[9 optional: move the registration to Cloudflare]
```

1. **New account (Omar).** Open https://dash.cloudflare.com/sign-up with the
   open-link skill. Use the email he wants to own it; turn on two-step login straight away
   (Profile → Authentication). Never run wrangler against another account of his while doing this.
2. **Add the domain (Omar).** Dashboard → Add a domain → type it → Free plan. Cloudflare copies
   the DNS records it can find, so check them against the registrar's list. It then shows **two
   nameservers** (`<name>.ns.cloudflare.com`). If DNSSEC is on at the registrar, turn it off there
   first, or the domain stops resolving after the switch; turn it back on in Cloudflare once active.
3. **Move the nameservers (Omar).** Recipe "Namecheap: point a domain at Cloudflare" in
   `../credential-walkthrough/recipes.md`. It takes minutes to a day.
   Claude checks with `python3 ~/.claude/skills/cloudflare-onboarding/scripts/cf-zone-check.py <domain>`
   (the repo's `make cf-zone` only exists after step 4). It works before any token exists: it
   reads the registry and the resolvers.
4. **Install into the repo (Claude).** From the repo root:
   `bash ~/.claude/skills/cloudflare-onboarding/scripts/install.sh . --session-start`.
   Exit 3 means one step is left that it will not do itself (it prints it; usually "add
   `env-check-staged` to your Makefile's `pre-commit` target"). Do that step, then run the repo's
   own checks. A repo with its own gate on hook files or Makefiles may need a line there too.
5. **Make the tokens (Omar), save each (Omar).** Recipes "Cloudflare: a deploy token" and
   "Cloudflare: a DNS token for one domain" in `../credential-walkthrough/recipes.md`. One token per
   job, limited to the one account and the one domain, with an end date about a year out. Saving:
   `make env-set NAME=CLOUDFLARE_API_TOKEN` (it asks for the value at a hidden prompt, writes
   `.env`, re-encrypts `.env.encrypted`). Also `make env-set NAME=CLOUDFLARE_ACCOUNT_ID` (not a
   secret, but it stays out of checked-in plain files).
6. **Back up the key (Omar).** `lpass login <email>` if needed, then `make env-keys-push`.
   Only the first time, and after a new key is made.
7. **Check (Claude).** `make cf-tokens` (each token works, where it was made, days left),
   `make cf-zone DOMAIN=<domain>`, `make env-check`, `make env-keys-status`. All must pass.
   Then commit `.env.encrypted`, `scripts/env/`, `env.mk`, the Makefile, `.gitignore`, the hook
   files it wrote (`.githooks/` or `.husky/pre-commit`) and `.claude/settings.json`. Stage by
   name; `.env` and `.env.keys` are ignored and must stay out.
8. **CI or Pages secrets (Claude reports, Omar decides).**
   `make push-secrets ARGS="--github owner/repo --pages project CLOUDFLARE_API_TOKEN"` only
   reports what is where. Adding `--push` replaces what the deploy uses, so it is Omar's call.
9. **Move the registration (later, optional).** A new domain is locked at its registrar for 60
   days. After that, Cloudflare Registrar charges cost price: Omar unlocks it at Namecheap, gets
   the transfer code, and starts the transfer in Cloudflare (Domain Registration → Transfer). The
   nameservers moved in step 3 are what matters day to day; this step only changes who bills.

**A new machine:** `lpass login <email>`, `make env-keys-pull`, `make env-bootstrap`,
`make env-check`. If the repo uses `.githooks/`, switch the hook on in the new clone:
`git config core.hooksPath .githooks` (or rerun `install.sh`, which does it and keeps the
committed hook as it is).

## Scripts — when to use each

The scripts live in `scripts/` next to this file; `install.sh` copies them into a repo's
`scripts/env/`, and the repo's `make` targets (from `env.mk`) call those copies.

| Script | What it does | When | Command (in an installed repo) |
| --- | --- | --- | --- |
| `install.sh` | copies the scripts in, writes `env.mk`, fixes `.gitignore`, wires the commit hook, adds the session-start check | step 4; again after the skill changes (safe to repeat) | `bash ~/.claude/skills/cloudflare-onboarding/scripts/install.sh . [--session-start]` |
| `env-set.sh` | saves one value from a hidden prompt into `.env`, then re-encrypts | every time Omar saves or renews a secret | `make env-set NAME=X` |
| `lib/formats.py` | the shape each saved secret should be (today the Supabase session-pooler address). `env-set` shows it before the prompt and refuses a wrong one without printing it; `env-check` checks every saved value | when one kind of secret keeps being pasted wrong, add its shape here. A repo's own shapes, and a pinned Supabase region (`STORE_REGION`), go in `scripts/env/lib/formats_local.py`, which the installer never writes | `python3 scripts/env/lib/envfile.py hint NAME` · `make env-check` |
| `env-sync.sh` | `encrypt` `.env` → `.env.encrypted`; `check` they match (names only); `bootstrap` the reverse | after editing `.env` by hand; on a new machine | `make env-encrypt` · `make env-check` · `make env-bootstrap` |
| `check-env-encrypted.sh` | refuses a plaintext value in any staged or tracked `.env*`, and `.env.keys` | the commit hook; `make env-check` | `make env-check-staged` |
| `env-keys.sh` | the private key to and from LastPass, and whether the two match (by fingerprint) | first setup, a new key, a new machine | `make env-keys-push` · `make env-keys-pull` · `make env-keys-status` |
| `cf-token-check.py` | each Cloudflare token: works / refused, made in the user profile or under the account, days left | after saving a token; at session start (silent when all is well) | `make cf-tokens [NAMES="A B"]` |
| `cf-zone-check.py` | the domain's nameservers at the registry, at the resolvers and at Cloudflare, and the next step | steps 3 and 7 | `make cf-zone DOMAIN=example.app` |
| `push-secrets.py` | reports, or with `--push` sends, named secrets to GitHub Actions and/or Pages, on stdin, using the repo's own Cloudflare account | step 8 | `make push-secrets ARGS="--github o/r --pages p NAME"` |
| `tests/run-all.sh` | all seven test files, in throwaway repos with made-up values | after changing any script here | `bash ~/.claude/skills/cloudflare-onboarding/scripts/tests/run-all.sh` (Node 20+) |

`lib/dotenvx.sh` pins dotenvx and keeps the key out of the Mac's Keychain (`--no-native`), so
`.env.keys` is really written. `lib/envfile.py` is the one reader and writer of `.env` lines.

## What the installer does with hooks

- **Husky repo:** the check goes into `.husky/pre-commit`, right after the first line.
- **A hooks folder inside the repo** (`core.hooksPath`): the check goes into its `pre-commit`,
  unless that hook only runs make; then the step left is "add `env-check-staged` to the
  Makefile's `pre-commit` target".
- **A hooks folder outside the repo** (shared by other repos): left alone; exit 3 says why.
- **No hooks folder:** it writes `.githooks/pre-commit`, points git at it, and writes a small
  pass-through for every hook already in `.git/hooks` (such as a leak scanner from the git
  template), so nothing that ran before stops running.

## Proven on a real domain

- `cf-zone-check.py`, on hifth.app (2026-11-11): it reads the move at the registry within minutes.
  The first version read RDAP, whose cache still showed Namecheap after the registry had switched;
  it now asks the registry's own nameservers directly and uses RDAP only if they don't answer.
- `install.sh`, into hifth (2026-11-11): exit 3 as expected (its hook only runs make); adding
  `env-check-staged` to `pre-commit:` finished it, and the commit check refused a made-up plain
  value. Running the scripts used to leave a `__pycache__` folder that got staged; they no longer
  write one (test in `install.test.sh`).

## Not proven yet

- `gh` and `wrangler` were only run against stand-ins in the tests: that each takes the value
  on stdin, and the `- NAME:` shape of `wrangler pages secret list`. Check on the first real push.
- The Namecheap and Cloudflare click paths in the recipes have not been walked yet, and the
  permission names may read "Write" where the recipes say "Edit". Fix the recipes on the first
  real run.

## Rules

- Node 20 or newer for anything that runs dotenvx (`nvm use`); the scripts refuse older Node
  with that message rather than failing strangely.
- A token is checked by `make cf-tokens`, never by echoing it, and never with a curl whose
  command line carries it.
- The account ID and the sign-in email stay out of checked-in plain files (backlog rows, docs).
- One token per job and per account. A "No access" or 403 later on is credential-walkthrough's
  job, not a reason to widen a token here.
