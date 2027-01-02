# cron.py

Write `next_run(expr, after)` in `cron.py`. It returns the first minute strictly after `after` (a naive
`datetime`) that matches the cron expression, with seconds and microseconds set to zero.

- Five fields: minute (0-59), hour (0-23), day of month (1-31), month (1-12), day of week (0-7; 0 and 7 are Sunday).
- Each field takes `*`, a number, a range `a-b`, a list `a,b-c`, and a step `*/n` or `a-b/n`. `a/n` means from `a` to the field's largest value in steps of `n`.
- Months also take `jan`-`dec` and days of week `sun`-`sat`, in any letter case, also inside ranges and lists.
- When day of month and day of week are both restricted, a day matches if **either** matches. A field that starts with `*` is not restricted.
  In every other case the day must match both fields, so `*/10` in day of month still limits the days.
- Shortcuts: `@hourly`, `@daily`, `@weekly`, `@monthly`, `@yearly`.
- Raise `ValueError` for anything invalid: a wrong number of fields, a value out of range, a backwards range, a step of zero, unknown words, and a schedule that can never run, such as `0 0 30 2 *`.
- It must be fast: every call finishes well under a second, also when the next run is years away.

Use only Python's standard library. `tests/test_cron.py` covers the basics; your work is also checked on cases you cannot see.
