---
name: manage-secret-config
description: Split a config's sensitive fields into LastPass while committing the rest to git. Use when the user wants some fields of a YAML/JSON config kept secret (names, ids, family ids, private URLs, tokens) but the rest checked in, asks what should live in LastPass vs. in the repo, wants to de-identify committed data by an opaque handle, or needs to onboard/rotate a record whose secrets live in LastPass. Backed by tools/secret_config.py (resolve / split / check) over a committed manifest; LastPass CLI (`lpass`) is the secret store.
---

# Manage secret config (LastPass-backed split)

## When to use

The user has a config where **some fields are sensitive and some are not**, and
wants the split enforced mechanically: secrets in LastPass, everything else
committed. Triggers: "keep X in LastPass but commit the rest", "what should be
secret vs checked in", "de-identify this config", "onboard a new student/record",
"rotate the secret", "our committed files shouldn't contain <name/id/url>".

The engine is `tools/secret_config.py` (stdlib + PyYAML). The store is the
`lpass` CLI (the user must be logged in: `lpass status`). This skill is the
workflow around it; the memory [[ixl-secret-config-split]] has the durable
mechanics, and the IXL calendar ([[build-ixl-learning-plan]]) is the first
consumer.

## Core principles

1. **The manifest is the contract.** A committed manifest names *which fields*
   are secret and *where* the LastPass note lives — never the values. It is safe
   to commit. Everything else is a pure transformation over it.
2. **Records are addressed by an opaque handle.** Committed files key each record
   by a non-identifying `handle` (`s1`, `s2`, …). The handle carries no meaning;
   LastPass maps handle → the identifying fields. This de-identifies the git
   history: nothing committed ties data to a person.
3. **Secrets never touch disk on read.** `resolve` hydrates in memory only. Only
   `split` writes files, and it writes the *stripped* (public) config.
4. **`check` is value-free.** It inspects field *names*, never values, so it is
   safe to run in a pre-commit hook and in CI.
5. **Public by default, secret by exception.** Only fields listed in the manifest
   are secret. If the user is "careless about X being public", leave X in the
   committed file; only route the fields they actually care about.

## The manifest

A YAML/JSON doc (commit it) declaring the split:

```yaml
backend: lpass
lpass_path: "Shared-Family/School/homework-cli/students/{handle}"  # {handle} template
collection: students          # the list-of-records key inside the config doc
handle_field: handle          # opaque public key on each record
secret_fields:                # routed to the lpass note as a JSON body
  - id
  - name
  - family_id
  - artifact_url
```

`collection` must name a **list** of record dicts in the config. Each record gets
a `handle`; its secret note lives at `lpass_path.format(handle=...)`.

## The three operations

Run: `python3 tools/secret_config.py {resolve|split|check} --manifest M --config C`

- **`split`** — full config (secrets inline) → writes one lpass note per record
  (JSON body via `--notes` on stdin), assigns handles to records that lack one,
  and rewrites the committed config with the secret fields removed. Run it once to
  migrate, and again whenever a secret changes. `--dry-run` prints what it would
  write to LastPass and touches nothing.
- **`resolve`** — public config + LastPass → the full config hydrated **in
  memory**, printed as JSON (never written to disk). Scripts import it and call
  `secret_config.resolve(config, manifest)`; the CLI form is for inspection.
- **`check`** — the committed config → exits non-zero and lists any record still
  carrying a declared secret field. Value-free. Use it as the pre-commit gate.

## Workflows

### Set up the split for a new config
1. Write the manifest (above). Pick a stable `lpass_path` under a shared folder.
2. Put the full records (secrets inline) in the config file.
3. `secret_config.py split --manifest M --config C` — writes the notes, rewrites
   the config to the de-identified public form.
4. `secret_config.py check --manifest M --config C` — **must exit 0** before you
   commit. Then commit the public config + the manifest.

### Onboard a new record
1. Add the full record to the config (secrets inline; leave `handle` unset — split
   assigns the next free `sN`).
2. `split` (writes its note, strips it), then `check` (must be clean), then commit.

### A script needs a secret at runtime
Import the engine and resolve on demand; never read committed files expecting the
secret to be there:
```python
import secret_config
manifest = secret_config.load_manifest(manifest_path)
config   = secret_config._load_doc(config_path)
full     = secret_config.resolve(config, manifest)   # secrets merged in, in memory
```
Use the resolved value transiently (e.g. a display name that goes only into
gitignored generated output). Never write a resolved secret back into a committed
file.

### Rotate / change a secret
Either `lpass edit --notes <path>` directly, or add the new value to the resolved
record and re-run `split` (it merges into the existing note). Re-run `check`.

## LastPass (`lpass`) conventions & gotchas

- Notes are **secure notes with a JSON body**. Write with the `--notes` flag and
  the JSON on stdin — never the interactive-editor template
  (`NoteType:\nNotes:\n…`), which produces a malformed note:
  `printf '%s' '<json>' | lpass add --non-interactive --sync=now --notes "<path>"`
  (`edit` instead of `add` to update). `secret_config.lpass_write_note` picks
  edit-vs-add automatically.
- **"Could not unbase64 the given bytes"** on a read right after a write is a
  stale local-cache race, not corruption. Fix: `lpass sync` then retry — the
  engine's `lpass_read_note`/`lpass_note_exists` already wrap reads in sync+retry.
- Read with `lpass show --notes "<path>"`; a genuine miss says "Could not find".
- The user must be logged in (`lpass login <email>` / `lpass status`). Never enter
  their master password for them.

## Pre-commit guard (recommended)

Wire `secret_config.py check` into the repo's pre-commit hook so a record that
still carries a secret field cannot be committed. For handle-keyed data files,
also reject any committed record file that carries an identifying key (e.g. a
`name`) or a non-handle filename. Keep the check value-free (names only) so the
hook never logs a secret.

## Notes
- One manifest per config shape. If a repo has several secret configs, give each
  its own manifest + `lpass_path` namespace.
- Handles are assigned in order (`s1`, `s2`, …) and are stable once written —
  never renumber them, or you orphan the LastPass notes.
- `check` passing is necessary but not sufficient: it only knows the fields the
  manifest declares. If a *new* sensitive field appears, add it to `secret_fields`
  first, then re-split.
