# Speak plainly


Everything a person reads is written in plain everyday words. That covers chat replies, AskUserQuestion
questions and their options, PR titles and bodies, commit messages and backlog lines. Write it so
someone who missed the last three sessions could act on it.

- **No house shorthand.** Say what the thing is, not its internal name:
  - "the page the store owner opens from the link", not "the share overlay";
  - "the starforgesystems review from Oct 11", not "run 143";
  - "mark that finding as not an issue", not "triage seq 19".

  A ledger id can follow the explanation in round brackets ("the gap where a renamed env file
  skips the scan (#4)"), and a file path can sit alongside it; neither replaces it. That holds every time the item
  comes up, even when it was explained a message ago: people don't remember what the numbers
  mean, and a review's numbers change between runs. A question built on bare numbers is not one
  the person can answer.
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

## Write to ASD-STE100 (Simplified Technical English)

Explain and document things in the style of ASD-STE100, the standard for simple technical English.
It applies to the same text as above: replies, questions and their options, commit messages, PR
titles and bodies, backlog lines, docs and skills. The core rules:

- **Short sentences.** An instruction has 20 words or fewer. A description has 25 words or fewer.
- **One instruction per sentence.** Write an instruction as a command: "Run the check", not "The
  check should be run".
- **Active voice and simple tenses.** Use present, simple past or simple future. Say who does
  what: "The guard blocks the commit", not "The commit is blocked".
- **One word, one meaning.** Use the same word for the same thing every time. Do not change words
  to sound varied. Do not use a word with two meanings when a word with one meaning is possible.
- **Short noun groups.** Use three nouns in a row at most. "The check that reads moved lines", not
  "the moved-line provenance check rule".
- **Keep the small words.** Keep "the", "a" and "that"; they make the sentence clear.
- **One topic per paragraph,** six sentences at most. Use a list when there are steps or several
  items.
- **A warning starts with the command.** "Do not merge yet: the check fails", not a long reason
  first.

The rules above come from the standard's writing rules; its word list (the approved dictionary)
is not copied here. When the standard and a rule above disagree, the rule above wins only for our
own terms that must stay.

(Omar, 2026-12-12: "explain in simple terms add to our claude md explaining and documenting things
with ASD-STE100 standard". This came after a question about the content-loss guard used long
sentences and internal words such as "a fully moved block may land in only one file".)
