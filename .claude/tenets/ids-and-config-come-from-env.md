# IDs and account settings come from .env, never written into a skill


An account ID, project ID, zone ID, org ID, bucket name, endpoint or anything else that names
*which* account or resource to use is a setting, not code. It lives in the repo's `.env`,
encrypted with dotenvx in the committed copy, and every skill, script, Makefile and doc reads it
by name. It is never typed into a skill, a script or a doc.

- **One name per setting.** A skill says `CLOUDFLARE_ACCOUNT_ID` and reads it from `.env`; it
  never says `273d…`. If two places disagree about the value, that is a question for the
  person, settled once in `.env`, not two names kept side by side.
- **Encrypted when committed.** The plain `.env` stays gitignored; the committed copy is the
  dotenvx-encrypted one, whatever that repo calls it (`.env`, `.env.encrypted`), and its key
  sits where that repo keeps it (often a password manager). Treat an ID the same as a
  secret even when it isn't one: it says which account to attack, and it ties repos together.
- **Read it safely.** Use the repo's own safe reader for dotenvx values where one exists, and
  fail loud, naming the variable, when it is missing (see "Fail loud").
- **Docs say the name, not the value.** "The account in `CLOUDFLARE_ACCOUNT_ID`", not the
  number. `.env.example` lists the name with an empty value.
- **Found one hard-coded? Move it.** Put the value in `.env`, re-encrypt, point the skill at
  the name, and remove the old copy in the same change. An ID already in git history may need
  the history rewritten; say so rather than leaving it.

(Omar, 2026-12-10: "why do skills hardcode this? these should come from .envs of relevant
repos"; "we should have a global tenant of not hardcoding ids like this in skills"; "these
kinds of things should come from .env and be dotenvx encrypted". This came after the
Naqsh sites repo's publish skill and its docs each recorded a different Cloudflare account ID,
and nobody could say which was live.)
