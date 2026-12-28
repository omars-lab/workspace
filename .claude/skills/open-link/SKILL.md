---
name: open-link
description: Open a link for Omar in the right browser - GitHub links in Firefox's Personal profile; Shopify, Cloudflare and Supabase dashboards in Google Chrome; anything else in the default browser. Use whenever Claude opens a page for Omar to look at or act on (a PR, an admin page, a dashboard, an auth link), when he says "open the links", "open it in Chrome/Firefox", or when another skill says to open a page. Do NOT use the bare `open <url>` for these sites.
---

# Open a link in the right browser

Run: `~/.claude/skills/open-link/scripts/open-link.sh <url> [<url> ...]`

## Scripts — when to use each

| Script | What it does | When | Command |
|---|---|---|---|
| `scripts/open-link.sh` | Picks the browser from each link's site and opens it; prints which one it used | Every time a page is opened for Omar | `~/.claude/skills/open-link/scripts/open-link.sh <url>...` |

## Which browser

| Site | Browser |
|---|---|
| github.com (PRs, issues, gists) | Firefox, **Personal** profile (found by name in Firefox's profile list, so a renamed folder still works) |
| developer.lametric.com | Firefox, **Personal** profile: claude-clock's Tampermonkey helper is installed there (2026-12-27) |
| Shopify admin and stores, Cloudflare, Supabase | Google Chrome |
| Anything else | Default browser |

- Omar asked for Shopify and Cloudflare in Chrome and GitHub in Firefox Personal (2026-11-05).
  Supabase goes to Chrome as a dashboard too; that one is an assumption, so change it if he says so.
- **Not yet checked:** what happens when Firefox is already open on another profile (Naqsh). It
  may put the link in that window, or show a "Firefox is already running" box. The script exits 0
  either way, so look at the screen the first time this happens and write the answer here.
- Add a site by adding a pattern to the `case` in the script, and a row here, in the same change.
- Opening a page is fine without asking. What happens on it (clicking, typing, submitting) is
  Omar's, or follows the browser rules.
