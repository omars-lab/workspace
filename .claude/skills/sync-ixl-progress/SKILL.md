---
name: sync-ixl-progress
description: Refresh a student's IXL practice-calendar done-state from their real IXL progress. Use when the user says they signed into IXL, wants to sync/refresh completion, mark done what the student actually finished, or check SmartScores against the calendar. Captures per-skill SmartScores from ixl.com — preferably via the automated Playwright script (`make ixl-capture`, LastPass-resolved login, session reuse), or manually in Claude in Chrome as a fallback — counts a skill done at SmartScore >= 80, and ADDITIVELY writes completions to BOTH stores (never unchecks): the student's private calendar artifact (Artifact db, via Claude) and the Durable Object that backs the public mirror (via `make ixl-sync-do`). Pairs with the build-ixl-learning-plan skill, which builds the calendar itself.
---

# Sync IXL Progress

## Purpose

Turn the student's **real IXL progress** into checked-off activities on their
practice calendar. The [[build-ixl-learning-plan]] skill builds the calendar and
its matched IXL codes; this skill reads how far the student actually got on those
skills (their **SmartScore**) and marks the matching calendar activities done.

Two policies are **locked** (confirmed with the user):

- **Done bar: SmartScore >= 80** (IXL's "Proficient" band). Configurable via
  `--threshold`, but 80 is the default and the intended meaning of "done".
- **Additive only.** This skill *only ever checks boxes*. A skill below 80 (or
  not yet practiced) is reported but never unchecks anything. Manual checks and
  prior syncs are always preserved. There is no "uncheck from IXL" path.

Repo: `homework-cli`. Files live under `teaching-aids/ixl/`.

## Prerequisites

- The calendar artifact already exists for this student (built + published by
  `build-ixl-learning-plan`), and its URL is the `artifact_url` field in the
  handle's LastPass note (identifying, never in git). Resolve it with
  `python3 tools/secret_config.py resolve --manifest
  teaching-aids/ixl/config/secrets.manifest.yaml --config
  teaching-aids/ixl/config/students.yaml`.
- Students are addressed by an opaque **handle** (`s1`, …); data files are keyed
  by handle and carry no name/family_id (see [[build-ixl-learning-plan]]'s
  "Layout & privacy" and the `manage-secret-config` skill).
- `lesson-plans/<handle>.json` exists with `matched[]` IXL codes per entry —
  those codes are exactly what this skill looks up on IXL.
- The user is **signed into IXL themselves** in Claude in Chrome. Never sign in
  for them; never enter their IXL credentials.

## Two stores (dual-write bridge)

Completions now live in **two** backends, and a sync writes **both**:

- **Durable Object** (`ixl-plans-do.omar-eid21.workers.dev`) — the source of
  truth for the **public mirror** (`ixl-plans.pages.dev/<handle>`). Written by a
  **script** (`make ixl-sync-do`), so the DO token flows dotenvx → script → HTTP
  and never touches Claude. See [[ixl-do-backend]].
- **Artifact `db`** — the store for the **private artifact page** (claude.ai);
  the artifact runs under a CSP that can't reach the DO, so it stays on `db`.
  Written by **Claude** (`write_db`), because only Claude can call it.

Both get the same computed rows, so the two surfaces agree. (End-state: if the
artifact page is retired in favor of the mirror, the `write_db` half drops and
only `make ixl-sync-do` remains.)

## The pipeline

Step 1 needs Claude in Chrome (capture). Step 2 is a deterministic script that
computes AND pushes to the DO. Step 3 is the Artifact `write_db` (Claude). Step 4
verifies both stores.

### 1. Capture SmartScores

**Preferred: the automated Playwright capture (`make ixl-capture`).** A robust,
unattended script drives a signed-in Chromium over the grade skill trees, reads
each started skill's SmartScore, joins slug→code via the committed catalog, and
writes `progress/<handle>.json` directly — no Claude-in-Chrome, no hand-copying
numbers.

```
make ixl-capture STUDENT=<handle> LPASS_ENTRY="<lastpass item name>"
  # runs in the dedicated `homework-cli` conda env (playwright + browser);
  # a bare `python` run is blocked by the require-conda-env hook.
```

- **Credentials resolve from LastPass at run time** — the script shells to
  `lpass show --username/--password "<item>"` and fills the browser form; the
  values are never printed, logged, committed, or seen by Claude. Requires
  `lpass login <you@email>` first (if the vault is locked, ask the user to run
  `! lpass login <you@email>` in the session).
- **Log in rarely; reuse the session.** After a successful login the browser
  session is saved to the gitignored `teaching-aids/ixl/.ixl-session.json` and
  reused **headless** on later runs. The first run (or after expiry) opens a
  **visible** window so a CAPTCHA can be cleared once by hand; `RELOGIN=1` forces
  a fresh login. Pass the LastPass item via `LPASS_ENTRY=` or export
  `IXL_LOGIN_ENTRY` — the item name is never committed.
- **Self-diagnosing.** The only fragile piece is the SmartScore badge selector;
  if the tree renders but no scores match, the run fails loudly with a sample
  node's HTML — pass the right one via `ARGS="--score-selector <css>"` (add
  `ARGS="--debug-dump"` to save page HTML). A CAPTCHA/login failure raises a
  clear, actionable error instead of looping. See
  `docs/issues/ixl-progress-capture.md`.

The script writes the same `progress/<handle>.json` shape below, so **step 2
onward is identical** whichever capture path produced it.

**Fallback: manual capture in Claude in Chrome.** If Playwright can't run (no
conda env, a persistent CAPTCHA, an IXL layout the selectors don't cover), the
user signs into IXL first, then in the signed-in tab:

- Load Chrome tools via ONE ToolSearch (`tabs_context_mcp, navigate, computer,
  read_page, get_page_text, ...`). Call `tabs_context_mcp` first; reuse the
  signed-in IXL tab if present, else have the user confirm they're signed in.
- Go to the student's IXL analytics / skills view. The reliable source is the
  **grade skill tree** (`https://www.ixl.com/math/grade-<N>` and
  `https://www.ixl.com/ela/grade-<N>`) or the student's **Trouble spots /
  Skills practiced** analytics page — anywhere each skill shows its SmartScore.
  A logged-in skill page shows the student's SmartScore next to each skill.
- We only need the SmartScore for the codes that appear in the student's
  `matched[]` (grep `lesson-plans/<handle>.json` for the set of codes). Look up
  those specific skills — don't scrape the whole tree.
- **Read the number, don't guess.** SmartScore is 0–100. If a skill has never
  been started it has no score → treat as not done (omit or set null).

Either way, `teaching-aids/ixl/progress/<handle>.json` is written (COMMITTED —
de-identified; SmartScores are not sensitive, but the file must carry no
name/family_id):
```json
{
  "student": "s1",
  "captured": "2026-09-12",
  "source": "ixl.com signed-in skill pages (Claude in Chrome)",
  "skills": {
    "math": { "CC.1": 90, "CC.3": 100, "BB.7": 70 },
    "ela":  { "FF.1": 80, "QQ.1": 40 }
  }
}
```
`student` is the **handle** (`s1`), never the real slug/name.
Codes are keyed **within subject** (`math`/`ela`) — a code like `CC.1` exists in
both, so it must live under the right subject, exactly as in the catalog.

### 2. Compute what's done, and push to the DO (script)
`make ixl-sync STUDENT=<handle>` (or `python3 teaching-aids/ixl/sync_progress.py
--student <handle>`, default `s1`; add `--threshold N` to change the bar). It
reads `progress/<handle>.json` + `lesson-plans/<handle>.json`, joins each matched
code to its SmartScore **within subject**, and writes
`out/<handle>-completions.json` — the deterministic, de-duped, sorted list of
completion doc ids at/above the bar. It prints how many are done vs left as-is,
and never emits an uncheck.

Then push those done rows to the **Durable Object** (the mirror's backend):

```
make ixl-sync-do STUDENT=<handle>
  # runs under dotenvx: sync_progress.py --student <handle> --push-do
```
`--push-do` PUTs each done row to the live DO (`{id, done:true, source:"ixl",
smartScore, syncedAt}`) via the shared `do_client.py` (auth + real User-Agent —
see [[ixl-do-backend]]). It's **additive + idempotent** (upsert), so re-running is
safe; it prints `ok/total` and exits non-zero if any write failed. The DO token
comes from dotenvx (`IXL_DO_TOKEN` / `IXL_DO_API_URL`) — never a Claude step, never
printed. `make ixl-sync-do` re-runs the compute too, so a single target does both.

### 3. Write completions to the artifact (Artifact tool `write_db`)
For each row in the `done` array of `out/<handle>-completions.json`, write to
the student's artifact (URL = the handle's `artifact_url` from LastPass)
**without republishing the HTML** — open calendar views update live via the
page's `onSnapshot`:

```
Artifact action:"write_db" url:<student artifact URL>
  db_op:"set" collection:"completions" doc_id:<row.doc_id>
  data:{done:true, source:"ixl", smartScore:<row.smartScore>, syncedAt:"<date>"}
```
`doc_id` is `` `${date}__${subjectKey}__${code}` `` — the exact key the page
reads. Use `db_op:"set"` (idempotent; re-running a sync is safe). Prefer a single
`db_op:"batch"` when writing more than a couple of rows. The page reads only
`v.done`; the extra fields (`source`, `smartScore`, `syncedAt`) are harmless
provenance. **Never `db_op:"delete"`** — this skill is additive.

### 4. Verify the writes landed (script), then confirm
Don't trust the writes blindly — verify every intended row actually landed as
`done:true`. Dump the whole `completions` collection and diff it against what the
compute step said should be done, using the **write-verification** mode of
`reconcile.py`:

```
Artifact action:"read_db" url:<student artifact URL>
  db_op:"list" collection:"completions" out_dir:<scratchpad>/dbdump
```
`out_dir` saves each doc to `<scratchpad>/dbdump/completions/<doc_id>.json`. Then:

```
make ixl-report STUDENT=<handle> DB_DIR=<scratchpad>/dbdump/completions
  # add --writes-only for the strict per-doc "did every row I just write land?"
python3 teaching-aids/ixl/reconcile.py --student <handle> --writes-only \
  --db-dir <scratchpad>/dbdump/completions
```
`--writes-only` is the narrow post-write check: per-`doc_id`, exact — it flags
`missing` (the `write_db` never landed) and `mismatch` (present but not
`done:true`), and exits non-zero on drift. (Plain `ixl-report`, without
`--writes-only`, is the broader per-skill drift report — see the
build-ixl-learning-plan skill; a per-date write can be `missing` there yet the
page still shows the skill done via a later day's doc, so use `--writes-only`
here.) If it reports drift, re-issue the failed `write_db`(s) and re-verify.

**Verify the DO store too** (no db dump needed — reconcile reads the DO directly):

```
make ixl-report-do STUDENT=<handle>                 # per-skill drift, reading the DO
make ixl-report-do STUDENT=<handle> ARGS=--writes-only   # strict per-doc_id
# = reconcile.py --student <handle> --from-do [...] under dotenvx
make ixl-worker-status STUDENT=<handle>             # raw dump of what the DO holds
```
`--from-do` fetches the live DO state and reconciles it against the same computed
expectation. One caveat: the **DO only stores `done` rows**, so a skill toggled
*off* reads as `missing`, not `mismatch` — expected, since this skill never
unchecks. `make ixl-worker-status` is the read-only inspector (plan hash +
completions with source/score) for eyeballing the DO directly.

Then tell the user how many activities were newly marked done and which matched
skills are still below the bar (so they know what's left to practice). The
calendar's existing views reflect the checks immediately; no republish needed.

## Notes & gotchas
- **Additive is a hard rule.** Even if a SmartScore dropped, do not uncheck. If
  the user explicitly wants a reset, that's a manual/`build` concern, not this.
- **SmartScore, not "done".** IXL has no binary "completed" flag; SmartScore is
  the signal. 80 = Proficient = our done bar.
- The catalog is the source of truth for which codes exist; only sync codes that
  are actually in the student's `matched[]`.
- The artifact renders in a sandboxed cross-origin iframe, so you can't
  introspect the live page — trust the `write_db` + `read_db` round-trip.
- `progress/<handle>.json` and `lesson-plans/<handle>.json` are **committed but
  de-identified** — SmartScores/plans are public-safe; the identity lives only in
  LastPass. Only `out/` is gitignored. Never write a name/family_id into these
  files (run `secret_config.py check` on the roster before committing). Artifact
  stays **private**.
- Avoid Chrome actions that trigger dialogs/alerts on IXL. Leave the signed-in
  tab open.
