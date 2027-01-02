# Ask only when it is hard to undo

Before asking a design question, ask yourself one thing: **how hard is this to change later?**

- **Easy to undo: do it.** Pick the option you would recommend, build it, and go on. Say the choice in one line at the end,
  with how to undo it. Don't show options, don't wait, and don't make it a "yes or no" on the way to something else.
- **Hard to undo: ask.** One question, the recommended option first, with what each option leads to. Go on with other
  work while it waits.

**How to tell.** It is hard to undo when at least one of these is true:

| Question | Hard | Easy |
|---|---|---|
| Has it left this computer? | Published, sent, a public name, an app store id | On a branch, on a local page |
| Does other data or code build on it? | A saved format, an id, a database change with real rows in it | A label, a colour, an order, a default |
| Would undoing lose something? | A delete with no backup, a name that can never be reused | A setting that goes back |
| What does changing it cost later? | Days of rework, real money | One small change and the usual checks |

No "hard" answer means: do it. Not sure? Make it easy to undo (a switch, a backup, a branch), then do it.

**These are not reasons to ask:**
- You found a better option after you built the first one. Change it.
- The change means running the checks again.
- You could write "(recommended)" with a clear reason. Then you have the answer.
- It changes what the person sees. Show them the result, not the question.

**What still waits for a yes** is the list in the global CLAUDE.md: a large spend, a delete with no backup, a change to
something live or published, a message to someone. This tenet doesn't shorten that list or add to it.

**Examples.**
- A link label could be `garden-app #12` or `acme/garden-app #12`. A label is one line of code: pick the clearer one and go on.
- The name a product is published under, or the shape of an id that is saved in people's files: ask.

(Omar, 2026-12-29: "how hard to update / undo .. if easy, do it, if hard, then ask". This came after a finished
feature waited for hours on whether a label should show the owner's name: "why are we pausing productivity to ask trivial
questions like this?")
