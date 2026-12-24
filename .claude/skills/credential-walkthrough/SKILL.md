---
name: credential-walkthrough
description: Walk Omar step by step through getting, changing or using a credential that only he can handle in a web dashboard - opening the exact page in Chrome, saying what to click, which permissions to tick, what to copy, the command he types to save it encrypted, and a check afterwards that never shows the value. Use when a deploy, migration or API call is blocked on a token, permission, login or SQL run in Cloudflare, Supabase, Shopify, GitHub or LastPass; when a "No access", 401 or 403 means a token lacks a permission; or when Omar asks "what do I open / what do I copy". Do NOT use to split config fields into LastPass (manage-secret-config) or to type, paste or read a secret value yourself.
---

# Credential walkthrough

Claude never types, pastes, reads or prints a secret. Omar does those parts. This skill makes
his part short and exact, and makes Claude's check afterwards prove it worked.

## The steps

1. **Name the block in one line.** What failed, and which permission or login it points at
   (for example: "Cloudflare refused the deploy with 403; the token lacks Workers Scripts: Edit").
2. **Look up the recipe** in `recipes.md` next to this file. If there is none, write one there
   first (page URL, clicks, what to copy, save command, check), then use it.
3. **Open the page(s) with the open-link skill:**
   `~/.claude/skills/open-link/scripts/open-link.sh <url>...`. Dashboards go to Chrome and
   GitHub to Firefox Personal. Never fill a credential field.
4. **Put non-secret helpers on the clipboard** when they save Omar typing, such as SQL files
   (`cat a.sql b.sql | pbcopy`). Never put a secret on the clipboard.
5. **Give Omar a numbered list**, one action per line, plain words: where to click, what to
   tick, what to copy, and the exact command he types in his own terminal, not with `!`. Where
   the repo has it (set up by the cloudflare-onboarding skill), that is `make env-set NAME=X`,
   which asks for the value at a hidden prompt and re-encrypts. Otherwise
   `./node_modules/.bin/dotenvx set NAME` followed by the value, which he types himself. Say
   what not to touch.
6. **Wait for him to say it's done, then run the recipe's check.** It must print no value.
   Report pass or fail plainly; on fail, say which step most likely didn't take.
7. **If a recipe was wrong or missing a step, fix `recipes.md`** in the same session.

## Rules

- One link per login. For OAuth logins that call back to `localhost`, see the wrangler
  recipe: a stale tab hitting the port kills the login.
- Run dotenvx under the repo's `.nvmrc` Node (bare `node` v18 fails silently and the value
  comes out empty, which looks like a permission error).
- Prefer a saved, scoped token over a browser login: it can be checked without a browser and
  never belongs to the wrong account.
