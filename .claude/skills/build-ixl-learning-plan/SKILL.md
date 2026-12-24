---
name: build-ixl-learning-plan
description: Build a per-student IXL practice calendar from a child's teacher lesson plans. Use when the user mentions IXL, a learning/lesson plan, FactsMgt, "what should <child> practice", building/updating a practice calendar, or matching a teacher's topic to IXL activities for a given grade. Captures plans from the FactsMgt family portal (Claude in Chrome), matches Math + Language Arts topics to grade-level IXL skills, and builds/republishes a private Claude artifact with done-tracking. To refresh done-state from the student's real IXL progress instead, use the sync-ixl-progress skill.
---

# IXL Learning-Plan Calendar

## Purpose

Give a child (default handle `s1`, grade 4) a **calendar-driven practice plan**:
each school day's Math and Language Arts lesson (pulled from the teacher's
FactsMgt portal) shown next to the grade-level **IXL activities** that strengthen
that exact topic, each with a done checkbox that persists. Everything is
**config-driven** by `teaching-aids/ixl/config/students.yaml` and reproducible
by script (same inputs -> byte-identical HTML), so it generalizes to any
student/grade by adding a roster entry.

Students are addressed by an opaque **handle** (`s1`, `s2`, …). The identifying
fields (human slug/`id`, real `name`, `family_id`, private `artifact_url`) live
**only in LastPass**; the committed roster and data files carry just the handle
plus public fields. See "Layout & privacy" below and the `manage-secret-config`
skill (`tools/secret_config.py`) for the split mechanics.

Repo: `homework-cli`. All IXL files live under `teaching-aids/ixl/`.

## Layout & privacy (read this first)

```
teaching-aids/ixl/
  config/students.yaml          # COMMITTED (de-identified): handle + grade, subjects, window
  config/students.example.yaml  # COMMITTED: template with placeholders
  config/secrets.manifest.yaml  # COMMITTED: which fields are secret + the lpass path template
  ingest_ixl_catalog.py         # scrape IXL grade math+ela -> catalog/grade-<N>.json
  catalog/grade-<N>.json        # COMMITTED (public): {subject, code, name, slug, url, category}
  expand_lesson_plans.js        # injected in Chrome to grow the FactsMgt iframe before screenshotting
  build_calendar.py             # catalog + plans + config -> out/<handle>-calendar.html
  run.py                        # driver: catalog(if stale) -> verify plans -> build -> publish checkpoint
  lesson-plans/<handle>.json    # COMMITTED (de-identified): captured plans + matched[] IXL codes
  progress/<handle>.json        # COMMITTED (de-identified): IXL SmartScore snapshot (sync-ixl-progress)
  out/<handle>-calendar.html    # GITIGNORED: generated artifact source (de-identified: shows the handle, no PII)
  out/<handle>-plan.json        # GITIGNORED: the live plan doc — write to plan/current in BOTH stores (artifact db + DO), no republish
tools/secret_config.py          # resolve/split/check engine (the manage-secret-config skill)
~/.claude/skills/build-ixl-learning-plan/
  SKILL.md                      # this file
  matching-rubric.md            # topic -> IXL-skill heuristics; READ AT RUN TIME when matching
```

**Identifying fields live in LastPass, never in git.** `secrets.manifest.yaml`
declares the secret fields — `id` (human slug like "yara"), `name`, `family_id`
(e.g. 3000685), and `artifact_url` — and the note path
`Shared-Family/School/homework-cli/students/{handle}`. The committed roster,
lesson plans, and progress are **de-identified**: keyed by the opaque handle,
with no name or family_id, so nothing in git ties the data to a child. The
**published page is also de-identified by default** — the build shows the handle
(`s1`) as the display label, so no PII reaches the artifact (the private
`artifact_url` is itself the secret that grants access, and keeping the name out
of the published bytes is what lets a republish clear the PII gate). Generated
`out/` is still gitignored; `--personalize` hydrates the real name from LastPass
into a purely-local `out/` file only (never republish a personalized build).
Resolve a full record with
`python3 tools/secret_config.py resolve --manifest .../secrets.manifest.yaml
--config .../students.yaml`; `check` (value-free) confirms no secret leaked into
the roster. **Published artifacts stay PRIVATE — never enable sharing.**

## The pipeline (5 steps, + an optional reconcile)

Steps 1 and 4 are deterministic scripts (`run.py`/Make run them). Steps 2, 3, 5
need Claude in the loop (Chrome automation, topic->skill matching, the Artifact
tool). `run.py` verifies the in-loop steps' outputs and prints checkpoints.
Step 6 (reconcile) is an on-demand health check, not part of a normal build.

### 1. Refresh the IXL catalog (scriptable)
`make ixl-catalog GRADE=<N>` (or `python3 teaching-aids/ixl/ingest_ixl_catalog.py
--grade <N> --subjects math,ela --out teaching-aids/ixl/catalog/grade-<N>.json`).
Grade 4 yields ~401 math + ~261 ela skills. The catalog is the **source of
truth for which codes exist** — never invent a code.

### 2. Capture lesson plans (Claude in Chrome)
The user must already be **signed in** to the FactsMgt family portal (do not sign
in for them). First **resolve the handle's secret fields** (`family_id`, `name`)
from LastPass — `python3 tools/secret_config.py resolve --manifest
teaching-aids/ixl/config/secrets.manifest.yaml --config
teaching-aids/ixl/config/students.yaml` — then build the portal URL from the
resolved `family_id`:
`https://sis.factsmgt.com/family-portal/en-us/student/lesson-plans?familyId=<family_id>&schoolCode=&bypassFamilyDashboard=true`

- Load Chrome tools via ONE ToolSearch (`tabs_context_mcp, navigate, computer,
  read_page, javascript_tool, ...`). Reuse the signed-in tab if open; else the
  user signs in.
- **Select + verify the right student** in the Student dropdown against the
  resolved `name` before reading — never trust the default.
- For each week in the window (`weeks_back` … `weeks_forward`, i.e. last/this/
  next): navigate the week, inject `expand_lesson_plans.js` via `javascript_tool`
  to grow the cross-origin iframe, then screenshot + `read_page` to read the
  cards. (The lesson-plan iframe is cross-origin `about:blank`; the parent frame
  can style the iframe element but cannot read its DOM, so capture is
  screenshot-based. See `docs/issues/factsmgt-lesson-plan-capture.md`.)
- Write `lesson-plans/<handle>.json`: `{student, grade, captured, subjects,
  weeks, entries:[{date, day, subject, topic, body, links, matched:[]}]}` where
  `student` is the **handle** (`s1`). Do **not** write `name` — it is a secret,
  resolved from LastPass at build time only. Keep only the configured `subjects`
  (Mathematics + Language Arts). This file is committed, so it must carry no
  identifying field (run `secret_config.py check` if unsure).

### 3. Match topics -> IXL codes (Claude Code)
**Read `matching-rubric.md` (next to this file) at run time** and follow its
procedure for every entry: subject first (Mathematics->math, Language Arts->ela),
pull concept keywords, prefer the most specific skill + 1–2 adjacent, recurring
routines (DOL, spelling, Word-of-the-Week) match their own skill not the day's
text, assessment/review days spread across the unit, skip only when nothing
in-subject is close. Write 2–4 real codes into each `matched[]`.

**Codes are unique only WITHIN a subject** (CC.1, BB.1, A.4 exist in both math
and ela). Always resolve/validate a matched code under the entry's subject key,
never against a global code->skill map. `grep '"code": "CC.8"'` the catalog to
confirm the code still maps to the intended skill name before writing it.

**Ad-hoc path:** if the user pastes a lesson-plan snippet in chat, run the same
matching and append one entry to `lesson-plans/<student>.json`, then rebuild +
republish.

### 4. Build the calendar HTML (scriptable)
`make ixl-build STUDENT=<id>` (or `python3 teaching-aids/ixl/build_calendar.py
--student <id>`; add `--standalone` to wrap a full HTML shell for local serving).
Writes **two** files: `out/<handle>-calendar.html` (the page) and
`out/<handle>-plan.json` (the live plan doc — see step 5). It groups entries into
weeks, builds a **matched-only** per-subject code index so `matched[]` resolves
within subject, and inlines the full catalog for the search tab. Deterministic:
no timestamps, sorted keys — same inputs → byte-identical HTML **and** plan JSON.

**The page opens on a month grid.** Three tabs: **Month** (default) → **Weeks** →
**Skill Catalog**. The month view is a whole-month calendar (CW week-number column,
Sun–Sat, ‹ › month nav) where each day cell shows at-a-glance per-subject
completion: a teal marker for Math and an orange one for English, each with three
states — **solid** = done, **half-filled** = partial progress, **ring** =
assigned-but-not-started — plus a green check when every assigned subject that day
is complete. Tapping a day jumps to the Weeks tab and flashes that day's cards. It
is a **pure render over the same completion store + dedup logic** (no new stored
data), so markers stay live with checkboxes and `plan/current` refreshes; the
"today" outline is computed at runtime and never baked, so determinism holds. The
Weeks view is the detailed drill-in (per-skill checkboxes) — it has no per-day
roll-up boxes; the Month view is the summary.

**Payload-driven from a single live doc.** The page renders from a `plan/current`
db doc (subscribed via `onSnapshot`) when present, with the full payload baked
into the HTML as the first-paint/offline fallback. A build stamps a content
`hash` into both, so the page adopts a newer live doc and ignores one identical
to its fallback. The static catalog stays baked (not in the live doc). This is
why a **content refresh = writing `plan/current`** (step 5), not a republish.
`plan/current` lives in **two stores**: the Artifact `db` (the private artifact
page reads it) and the **Durable Object** (the public
`ixl-plans.pages.dev/<handle>` mirror reads it — see `docs/issues/ixl-durable-objects.md`).
A content refresh writes **both** (step 5, path a); a republish is only for a
shell/layout/logic change.
Duplicate IXL activities are suppressed once done on any day (they count as
satisfied), and iPad/phone layouts come from the one shell via CSS — no
per-device build. See `docs/issues/ixl-payload-driven.md`.

The page declares `capabilities:{db:{}}`. Completion doc id is
`` `${date}__${subj}__${code}` `` in collection `completions` (kept **separate**
from `plan/current`, so a plan refresh never disturbs done-state); localStorage
fallback key `'ixl-done-'+student.id` (where `student.id` is the **handle** `s1`,
so the client key never carries an identifier); theme key `'ixl-theme'`. The
page title/heading show the **handle** (`s1's Practice Plan`) — the build is
de-identified by default, so no name reaches the published bytes (this is what
lets a republish clear the PII gate). `--personalize` hydrates the real name from
LastPass into a local-only `out/` file; never republish a personalized build. On
load it reads existing completions; on toggle it writes; both a checkbox and a
click on the row body (not the IXL link) toggle done.

### 5. Publish / refresh (Artifact tool)
Two paths — pick by what changed:

**(a) Content-only refresh** (new week's plans/matches, no shell/layout/logic
change): **do not republish.** A content refresh is a **dual-write** to the two
plan stores — do **both**:

- **Artifact `db`** (the private artifact page's source). Write
  `out/<handle>-plan.json` to the artifact's `plan/current` doc with the Artifact
  tool's `write_db`: `action:write_db, url=<artifact_url>, db_op:set,
  collection:"plan", doc_id:"current", file_path=out/<handle>-plan.json`. Every
  open artifact page picks it up live via `onSnapshot`; `completions/*` is
  untouched.
- **Durable Object** (the public mirror's source of truth). Run
  `make ixl-plan-do STUDENT=<handle>` — it rebuilds the plan doc and PUTs
  `plan/current` to the live DO under dotenvx (no token baked into any file). The
  mirror (`ixl-plans.pages.dev/<handle>`) and any DO-backed page adopt it live via
  the Worker WS. Without this, the mirror keeps serving its **baked** plan snapshot
  and a content refresh never reaches it.

Both write the same `plan_doc` (same content `hash`), so the two stores stay in
lockstep and neither disturbs `completions/*`. This is the common weekly case and
the whole point of the payload-driven + DO rework. (Symmetric to the
sync-ixl-progress dual-write: `write_db` for the artifact, `make ixl-sync-do` for
the DO.)

**(b) Shell change** (new render/layout/logic, or a first publish): republish the
page. Resolve the handle's `artifact_url` from LastPass (`secret_config.py
resolve`, or `run.py` prints it at the publish checkpoint). If set, **read that
artifact, then republish `out/<handle>-calendar.html` to the same URL** (pass
`url=`), keeping it private with `capabilities` omitted (the stored `db`
declaration carries forward). If not set, publish a NEW artifact (favicon 📚🗓️,
private, `capabilities:{db:{}}`) and **store its URL as the `artifact_url` field
in the handle's LastPass note** (the URL grants access to a page showing the
child's real name, so it is a secret — never write it to git). Update the secret
with `secret_config.py split` after adding the field to the resolved record, or
`lpass edit --notes Shared-Family/School/homework-cli/students/<handle>`. **After
a republish, also write `plan/current` (path a, both stores)** so the live docs
match the newly baked fallback.

A shell change also has to reach the **public mirror**, whose HTML is baked and
StatiCrypt-encrypted (a `plan/current` write alone won't carry new layout/logic
there). Redeploy it: `make ixl-cloudflare STUDENT=<handle> PUSH=1` (rebuilds
standalone → re-encrypts with the DO token → uploads to `ixl-plans.pages.dev`).
See the sync flow in `docs/issues/ixl-cloudflare-mirror.md` and the
`ixl-pages-mirror` memory. (Content-only refreshes skip this — path a's
`make ixl-plan-do` already updates the mirror live.)

**(c) Move the shared-version pin (after every republish, if the share link is
version-pinned).** A republish creates a NEW version but does **not** change which
version the child's shared link serves. If the artifact's **Shared version** is
pinned to a specific version (the default when you last pinned one — e.g. "V7"),
viewers stay on that old version across republishes until you move the pin.
`Artifact action:read` confirms the state in its header ("viewers currently see
this version, but will not see future publishes until the share pin is moved").
Moving the pin is **outward-facing** (it changes what the child sees) — confirm
with the user first (AskUserQuestion), then move it via the host-page Share UI in
Claude in Chrome:
  1. `navigate` to the `artifact_url`. The **claude.ai chrome around** the
     artifact (Share button, avatar, comment) is reachable via `read_page` /
     `computer`; only the artifact **interior** (tabs, checkboxes) is the
     sandboxed iframe that computer clicks can't reach — so drive the Share dialog
     from the host controls, not the page body.
  2. Click the top-right **Share** button (`read_page` lists it as
     "Share, shared with anyone who has the link").
  3. In the dialog, open the **Shared version** control and pick the new version
     (e.g. "Version 10"), **or pick "Latest" once** so every future publish
     propagates automatically and this step is never needed again.
  4. Confirm the dialog shows the chosen version, then close it. Re-`read` the
     artifact: the "will not see future publishes" warning is gone when the pin is
     current.
  The screenshot/tab pixel space can differ from the CSS viewport (a ~1.6×
  scale), so if a click misses, read the viewport size from `read_page` and scale
  the coordinate; host controls respond, artifact-interior clicks do not.

- **Never enable sharing.** Report the link to the user.

`run.py` (`make ixl-run STUDENT=<id>`) chains 1→4 and prints the step-5
checkpoint (it cannot publish; that's the Artifact tool).

### 6. Reconcile the calendar against reality (script, on demand)
When you want to confirm the child's page still matches the plans + IXL progress
(e.g. "is anything out of sync?", a plan changed, or after a sync you want a
health check beyond the write-verify), run the **drift report**. Dump the db, then
diff it per-skill:

```
Artifact action:"read_db" url:<artifact_url>
  db_op:"list" collection:"completions" out_dir:<scratchpad>/dbdump
make ixl-report STUDENT=<handle> DB_DIR=<scratchpad>/dbdump/completions
```
This is the **per-`(subject,code)` done-anywhere** view — it matches how the page
actually renders (a skill shows done if done on *any* assigned day, via the
canonical-day collapse; see `docs/issues/ixl-payload-driven.md`). Buckets:
`missing` (a matched skill IXL says is proficient but nothing in the db marks
done anywhere — a lost sync), `stale` (an ixl-sourced done whose score is now
below threshold or is no longer matched), `orphan_ixl` (an ixl done for a skill
the plan dropped), `orphan_manual` (a hand-checked extra — info only), `ok`.
Exits non-zero on real drift.

This differs from the sync skill's **`--writes-only`** check on purpose: that one
is per-`doc_id` exact ("did each row I just wrote land?"), so a per-date write can
be `missing` there while this report is clean because a later day's doc satisfies
the same skill. Use `--writes-only` right after a write; use plain `ixl-report`
to ask whether the page as a whole reflects reality.

## Onboarding a new student or grade
1. Add a `students.yaml` entry with the **full** fields (secrets inline for now):
   `id, name` (exact portal dropdown label), `grade`, `family_id`,
   `subjects: [Mathematics, Language Arts]`, `date_window`. Leave `handle` unset —
   `split` assigns the next one (`s2`, …).
2. **Split the secrets out:** `python3 tools/secret_config.py split --manifest
   teaching-aids/ixl/config/secrets.manifest.yaml --config
   teaching-aids/ixl/config/students.yaml`. This writes the LastPass note and
   rewrites the roster to the de-identified public form (handle + public fields).
   Verify with `secret_config.py check` (must exit 0 before committing).
3. `make ixl-catalog GRADE=<grade>` if that grade's catalog is missing.
4. Run steps 2–3 above (Chrome capture for that handle, then match). Data files
   are keyed by the handle and carry no name.
5. `make ixl-build STUDENT=<handle>` → publish a **separate private** artifact →
   store its URL as `artifact_url` in that handle's LastPass note.

## Notes
- Leave the signed-in FactsMgt tab open between weeks (closing forces re-login).
- Avoid Chrome actions that trigger dialogs/alerts (Print / Print Week) — a modal
  dialog freezes the extension.
- The artifact renders in a sandboxed cross-origin iframe, so `javascript_tool`
  (top claude.ai frame) cannot introspect the published page's window/DOM. Verify
  toggle/persist logic on the local `--standalone` build served over
  `http://localhost:<port>` (the extension can't open `file://`).
