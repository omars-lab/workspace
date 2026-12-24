# Icons over emojis

On anything people look at, use icons, not emojis.

**Why.** An emoji is drawn by the phone or computer, so it looks different on each one. It brings
its own colours, so it ignores the page's palette and its light and dark modes. A row of emojis is
also a common sign of a page that nobody designed. An icon takes the page's colour, size and line
weight.

**How.**

- Use one icon set per page or product, the one the repo already has. Do not mix sets.
- Give the icon the text's colour (`currentColor`) and one of the page's set sizes.
- An icon beside words is decoration: hide it from screen readers (`aria-hidden="true"`). An icon
  alone, such as a button, needs a label.
- Swap by meaning, not by likeness. If no icon adds meaning, use none.
- When you work on a page that has emojis, swap them in the same change.

**Outside this rule.** Plain-text places that cannot show an icon: a chat message, a note's title,
a commit message, a terminal line. Words a person wrote and is quoted for keep their emojis.

(Omar, 2026-12-22: "we should have a tenant of icons over emojies / replae them in the hub", while
looking at the portfolio site's summary section.)
