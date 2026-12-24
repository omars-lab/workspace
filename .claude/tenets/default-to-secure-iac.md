# Default to secure infrastructure as code

A setting on a service (a store, a cloud account, a DNS zone, a repo's settings) is written in a
file in the repo and applied by a script, not clicked in an admin page. Clicks are the exception,
written down and checked.

- **Look for the API before asking for a click.** Before putting "set X in the admin" on the
  person's list, check the service's own API or schema for a way to write it. Check the schema
  itself, not a search summary: an API often gains the field before the docs say so.
- **Plan, then apply.** The script has a dry run that shows each setting as `same`, `update` or
  `admin`, and writes nothing. The real run writes only what differs, so a second run changes
  nothing. Use the standard tool where one exists (Terraform, the vendor's CLI or config file)
  before writing a script of our own.
- **A setting the API can't write still lives in the file.** Mark it admin-only, with the admin
  page. The plan reads it back and fails, naming that page, until it matches. The click becomes a
  checked step, not a note someone may forget.
- **Secure by default.** The file holds no secret: tokens come from the repo's encrypted `.env`
  (see "IDs come from .env"). The script uses the access the repo already has. The plan prints
  whether a value matches, never the value. A guard stops it reaching production unless asked,
  and the plan runs against production before a promotion.
- **Keep the promise and the setting together.** When a page or a document promises a setting
  ("free shipping over $50"), a check compares the two, so neither can change alone.

(Omar, 2026-12-14: "can we not programtically set these settings? what would it take to do so?
tenant wise - we should default to secure IAC". This came after three store settings were put on
his list as admin clicks. The API could write the shipping one. The store's free rate was $70,
while its shipping page promised $50.)
