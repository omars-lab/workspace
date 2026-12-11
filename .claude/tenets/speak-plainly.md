# Speak plainly


Everything a person reads is written in plain everyday words. That covers chat replies, AskUserQuestion
questions and their options, PR titles and bodies, commit messages and backlog lines. Write it so
someone who missed the last three sessions could act on it.

- **No house shorthand.** Say what the thing is, not its internal name:
  - "the page the store owner opens from the link", not "the share overlay";
  - "the starforgesystems review from Oct 11", not "run 143";
  - "mark that finding as not an issue", not "triage seq 19".

  A ledger id (`#471`) or a file path can sit alongside the explanation, but never replaces it.
- **Never refer to a task, finding or item by its number alone.** Say what it is, every time,
  even when it was explained a message ago: "the gap where a renamed env file skips the scan",
  not "#4". People don't remember what the numbers mean, and a review's numbers change between
  runs. A number can follow the description in brackets, for the record; a question built on
  bare numbers is not one the person can answer.
- **One idea per sentence, the point first.** Lead with what happened or what you need, then
  give the detail.
- **Options read like choices, not specs.** Each AskUserQuestion option says in plain words what
  happens if you pick it. The pros/cons/implications rule below still applies, in plain words.
- **When one of our terms can't be avoided,** explain it in a few words the first time.

(Omar, 2026-10-12: "lots of jargon". This came after Omar had to ask what a question about sharing a
store report meant, because it was written in internal shorthand. A 2026-09-21 rule said
the same thing, but it sat inside a wiki-only section.)

(Omar, 2026-12-11: "we need to add a tenant about never refrerencing taks by number, to simply
expaling th taks every time"; "i don't remeer what all these nubmers mean". This came after a
sign-off question listed review findings as "#3, #4, #7, #12, #13 and #14", and his answer
named numbers from a different review run.)
