# Recipes

Each recipe: page, what Omar does, what he saves, how Claude checks. Add one when a new
dashboard step comes up; fix one when it turns out wrong.

## Cloudflare: let the sites token deploy Workers

- **When:** `wrangler deploy` says "No access to the specified resource" (403), while
  `make -C earlbear-sites signals-ingest-auth-check` says the token can read Workers.
- **Page:** https://dash.cloudflare.com/profile/api-tokens
- **Omar:**
  1. Find the token the sites repo uses (the one with Cloudflare Pages permissions). Click
     the "..." menu beside it, then Edit.
  2. Under Permissions, click "+ Add more": Account → Workers Scripts → Edit.
  3. Under Account Resources, make sure the EarlBear account (`aedb5fa5…`) is included.
  4. Continue to summary, then Update token. The value stays the same, so `.env` doesn't change.
  - Making a new token instead: save it in `earlbear-sites` with
    `./node_modules/.bin/dotenvx set CLOUDFLARE_API_TOKEN <token>`.
- **Check:** `make -C earlbear-sites signals-ingest-deploy` under Node 22. It worked if it
  prints a `workers.dev` URL. Trail: `earlbear-sites/docs/issues/worker-deploy-login.md`.

## Namecheap: point a domain at Cloudflare

- **When:** a domain bought at Namecheap has been added to a Cloudflare account, and Cloudflare
  shows its two nameservers (step 3 of the cloudflare-onboarding skill).
- **Page:** https://ap.www.namecheap.com/domains/list/
- **Omar:**
  1. Beside the domain, click Manage.
  2. Under Nameservers, change "Namecheap BasicDNS" to "Custom DNS".
  3. Type the two names Cloudflare showed, one per line, exactly (`<name>.ns.cloudflare.com`).
  4. Click the green tick to save. Nothing else on the page needs changing.
  - If DNSSEC is on (Advanced DNS tab), turn it off first, or the domain stops resolving.
- **Check:** `make cf-zone DOMAIN=<domain>` in the repo (or the skill's
  `scripts/cf-zone-check.py <domain>`). It says what the registry, the resolvers and Cloudflare
  each see, and the next step. Minutes to a day; it clears by itself once the registry agrees.

## Cloudflare: a deploy token (Pages and Workers, one account)

- **When:** a repo deploys to a Cloudflare account and Claude needs to run wrangler for it.
- **Page:** https://dash.cloudflare.com/profile/api-tokens → Create Token → Create Custom Token.
  (A token made under the account instead, at Manage Account → Account API Tokens, also works and
  survives Omar leaving the account; it cannot touch Registrar.)
- **Omar:**
  1. Name it `<repo> deploy (Claude) <yyyy-mm>`.
  2. Permissions, only what the repo uses: Account → Cloudflare Pages → Edit; Account → Workers
     Scripts → Edit; Account → D1 → Edit (only with a database); Account → Account Settings → Read.
     *Unconfirmed:* the dashboard may say "Write" where this says "Edit"; pick the one that is
     not "Read".
  3. Account Resources: Include → the one account. Zone Resources (if asked): the one domain.
  4. TTL: an end date about a year out.
  5. Continue to summary → Create Token. Copy it once.
  6. In the repo, in his own terminal (not with `!`): `make env-set NAME=CLOUDFLARE_API_TOKEN`
     and paste at the hidden prompt. Also `make env-set NAME=CLOUDFLARE_ACCOUNT_ID` if not saved.
- **Check:** `make cf-tokens`. It says "works", where it was made, and the days left.

## Cloudflare: a DNS token for one domain

- **When:** Claude needs to add or change DNS records for one domain (for example to point it
  at a Pages project).
- **Page:** same as the deploy token.
- **Omar:** Custom Token named `<domain> DNS (Claude) <yyyy-mm>`. Permissions: Zone → Zone →
  Read; Zone → DNS → Edit (*unconfirmed:* may read "Write"); add Zone → Workers Routes → Edit
  only if a Worker serves the domain. Zone Resources: Include → Specific zone → the domain. End
  date about a year out. Save with `make env-set NAME=CLOUDFLARE_DNS_TOKEN`.
- **Check:** `make cf-tokens NAMES=CLOUDFLARE_DNS_TOKEN` then `make cf-zone DOMAIN=<domain>`
  (it uses this token to ask Cloudflare about the domain).

## Supabase: run table files in shopify-intake

- **When:** migrations need applying, and no working Supabase access token is available.
- **Page:** https://supabase.com/dashboard/project/rkezgpfemeecygmiyixa/sql/new
- **Claude first:** `cat <files in order> | pbcopy` (SQL only, no secrets).
- **Omar:** paste into the editor, click Run, and say whether it shows "Success. No rows returned".
- **Check:** ask Omar to run the check query from the migration PR, or run it via the access
  token if one works. It should show RLS on and the anon key unable to read.

## Supabase: a fresh access token (so Claude can run SQL itself)

- **Page:** https://supabase.com/dashboard/account/tokens
- **Omar:** Generate new token, name it after the repo and date, copy it, then in the repo run
  `./node_modules/.bin/dotenvx set SUPABASE_ACCESS_TOKEN <token>`. Make sure nothing else ends
  up on that line (the sites `.env` line once had text run on after the token).
- **Check:** a read-only Management API call (list projects) that prints only the project names.

## wrangler browser login (fallback only)

- Omar runs `npx wrangler login` in his own terminal on this Mac and approves in Chrome on this
  Mac. Close older Cloudflare login tabs first.
- From a Claude session it failed three times on 2026-11-04: a callback from an exited run, then
  "Received query string parameter doesn't match", because a stale tab hit `localhost:8976`
  first. Any wrong hit ends the login; start a new one.
- **Check:** `npx wrangler whoami` shows the EarlBear account.

## App Store Connect API key (so Apple's tools can check and upload an app)

- **When:** an app upload or Apple's own check needs the key, or a repo's release setup check
  says "App Store Connect key file: missing" (hifth: `make app-release-setup`).
- **Page:** https://appstoreconnect.apple.com/access/integrations/api (Users and Access,
  Integrations, App Store Connect API; the first time it shows "Permission is required" and a
  Request Access button: click it, tick the agreement, Submit. A one-person team was approved
  at once on 2026-11-16, and the page then shows "Generate API Key").
- **Omar:** under Team Keys (not Individual Keys) click Generate API Key or +, name it after the app, access App Manager, Generate. Click
  Download at once (Apple offers the .p8 only once). In his own terminal:
  `mkdir -p ~/.appstoreconnect/private_keys && mv ~/Downloads/AuthKey_*.p8 ~/.appstoreconnect/private_keys/ && chmod 600 ~/.appstoreconnect/private_keys/AuthKey_*.p8`.
  Then save the key ID and the issuer ID (neither is secret) in the repo's encrypted settings:
  `make env-set NAME=ASC_KEY_ID` and `make env-set NAME=ASC_ISSUER_ID`. Never paste the .p8.
  Access: pick App Manager alone. It cannot answer reviews (only Admin and Customer Support
  can), and a key's access can't be changed once it is made.
- **Claude, if Omar puts an id on the clipboard instead:** pipe it straight in,
  `pbpaste | tr -d '[:space:]' | bash scripts/env/env-set.sh ASC_ISSUER_ID`, but check its shape
  in the **same command** first (`pbpaste | grep -qE '^[0-9a-f-]{36}$' && …`). A shape check run
  a step earlier is not enough: on 2026-11-16 the clipboard changed between the check and the
  save, and a 14-character value was saved as the issuer ID.
- **Never put the .p8 in dotenvx, even encrypted**, in a public repo: the history keeps it for
  good, and Apple's tools read a file anyway. A lost key is revoked and remade.
- **Check:** the repo's setup check (hifth: `make app-release-setup`) says ok for the key file
  and the ids; it prints neither id and never reads the key's contents.

## Sign in with Apple key (so a server can end a reader's link with Apple)

- **When:** an app with Sign in with Apple lets readers delete their account. Apple's review
  requires the deletion to also end the Apple link, and only a server holding this key can ask
  for that. It is a different key from the App Store Connect one above.
- **First:** the app's ID must allow Sign in with Apple. hifth: `make app-profile-allows` says
  yes for each signing profile (it did on 2026-11-18). A no means tick it on the ID under
  Identifiers, then let Xcode download the profiles again.
- **Page:** https://developer.apple.com/account/resources/authkeys/add (Certificates,
  Identifiers & Profiles, Keys, +).
- **Omar:** Key Name with no punctuation, e.g. "Hifth Sign In" (the page refuses
  `@ & * ' " - .`, so "sign-in" fails). Key Usage Description is optional; a plain sentence
  with none of those characters. Tick Sign in with Apple only, leave every other service
  unticked. A red "This service must have one identifier configured" is expected until you
  click Configure, pick the app's ID as the Primary App ID and Save. Then Continue (top right),
  Register. (hifth keeps the page field by field in its app-setup skill, step ⑥.) Click Download at once (Apple offers
  the .p8 only once). In his own terminal:
  `mkdir -p ~/.appstoreconnect/sign-in-with-apple && mv ~/Downloads/AuthKey_*.p8 ~/.appstoreconnect/sign-in-with-apple/ && chmod 600 ~/.appstoreconnect/sign-in-with-apple/AuthKey_*.p8`.
  Its own folder, not `private_keys/`, so the upload tools never mistake it for theirs. Keep the
  file's name: the key id is read from it.
- **Save it where the server reads it**, never in dotenvx: hifth sends it to the Cloudflare Pages
  project with `make hifth-app-apple-key ARGS="--save <that file>"`, which checks the file is a
  P-256 key outside the repo, adds the key id and the team id, and prints none of them.
- **Check:** `make hifth-app-apple-key` prints set or not set for each of the three settings.
  If it says "not loaded", the repo's saved Cloudflare keys were not loaded (run it through make).
  First run 2026-11-18: set three times, with the saved Cloudflare token (it can write to the
  Pages project, so no extra permission was needed).
- **No LastPass copy, on purpose** (Omar, 2026-11-18): same rule as the upload key. Cloudflare
  keeps the server's copy, so a lost laptop breaks nothing; a lost file means make a new key,
  save it, revoke the old one.
- **Claude may move the downloaded file** (`mkdir -p`, `mv -n`, `chmod 600`, then `stat -f %Sp`
  to show the mode). That never opens the file. The `--save` stays Omar's, in his own terminal.
