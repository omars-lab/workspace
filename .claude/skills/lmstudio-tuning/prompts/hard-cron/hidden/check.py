"""Check next_run() against a slow, separate answer: each candidate minute is tested field by field."""
import os, signal, sys
from datetime import datetime as D, timedelta as T
sys.path.insert(0, os.getcwd())
S = lambda *a: set(a)
R = lambda a, b, s=1: set(range(a, b + 1, s))
M, H, DM, MO, DW = R(0, 59), R(0, 23), R(1, 31), R(1, 12), R(0, 6)
# expression, start, the sets its fields mean (worked out by hand), either = day-of-month OR day-of-week
GOOD = [
    ("5 4 * * *", D(2026, 3, 9, 4, 5), S(5), S(4), DM, MO, DW, 0), ("0 0 29 2 *", D(2096, 3, 1), S(0), S(0), S(29), S(2), DW, 0),
    ("0 0 29 2 *", D(2024, 2, 29), S(0), S(0), S(29), S(2), DW, 0), ("0 12 13 * 5", D(2026, 1, 1), S(0), S(12), S(13), MO, S(5), 1),
    ("0 12 13 * 5", D(2026, 1, 9, 12), S(0), S(12), S(13), MO, S(5), 1), ("0 0 */10 * 1", D(2026, 1, 1), S(0), S(0), R(1, 31, 10), MO, S(1), 0),
    ("0 0 1 * */2", D(2026, 1, 2), S(0), S(0), S(1), MO, S(0, 2, 4, 6), 0), ("30 6 * * 7", D(2026, 1, 1), S(30), S(6), DM, MO, S(0), 0),
    ("0 0 * * 5-7", D(2026, 1, 1), S(0), S(0), DM, MO, S(5, 6, 0), 0), ("7/20 * * * *", D(2026, 1, 1, 0, 50), S(7, 27, 47), H, DM, MO, DW, 0),
    ("10-40/15 1,3 * * *", D(2026, 1, 1, 1, 40), S(10, 25, 40), S(1, 3), DM, MO, DW, 0), ("0 0 31 * *", D(2026, 1, 31), S(0), S(0), S(31), MO, DW, 0),
    ("59 23 31 12 *", D(2026, 12, 31, 23, 59), S(59), S(23), S(31), S(12), DW, 0), ("0 0 1 JAN,Jul *", D(2026, 1, 1), S(0), S(0), S(1), S(1, 7), DW, 0),
    ("0 8 * mar-may Tue", D(2026, 5, 27), S(0), S(8), DM, S(3, 4, 5), S(2), 0), ("@hourly", D(2026, 1, 1, 5, 0, 1), S(0), H, DM, MO, DW, 0),
    ("@weekly", D(2026, 1, 1), S(0), S(0), DM, MO, S(0), 0), ("@monthly", D(2026, 1, 1), S(0), S(0), S(1), MO, DW, 0),
    ("@yearly", D(2026, 1, 1), S(0), S(0), S(1), S(1), DW, 0), ("*/7 * * * *", D(2026, 1, 1, 0, 56, 59, 999), R(0, 59, 7), H, DM, MO, DW, 0),
    ("0 0 15,31 2,4 wed", D(2026, 4, 30), S(0), S(0), S(15, 31), S(2, 4), S(3), 1), ("  0   0  *  *  * ", D(2026, 1, 1), S(0), S(0), DM, MO, DW, 0),
    ("0 0 * * sat-sun", D(2026, 1, 1), None, 0, 0, 0, 0, 0), ("0 0 */31 2 *", D(2026, 1, 1), S(0), S(0), S(1), S(2), DW, 0),
]
BAD = ["* * * *", "* * * * * *", "60 * * * *", "* 24 * * *", "* * 0 * *", "* * 32 * *", "* * * 13 *", "* * * * 8", "5-1 * * * *", "*/0 * * * *", "* * * foo *",
       "", "-1 * * * *", "1, * * * *", "1-2-3 * * * *", "@never", "0 0 30 2 *", "0 0 31 4,6 *", "* * mon * *", "1.5 * * * *"]


def slow(after, m, h, dm, mo, dw, either):
    d = D(after.year, after.month, after.day)
    while True:
        wd = (d.weekday() + 1) % 7
        if d.month in mo and ((d.day in dm or wd in dw) if either else (d.day in dm and wd in dw)):
            for hh in sorted(h):
                for mm in sorted(m):
                    if d.replace(hour=hh, minute=mm) > after: return d.replace(hour=hh, minute=mm)
        d += T(days=1)


def late(*a): raise TimeoutError
signal.signal(signal.SIGALRM, late)
ok = n = 0
try:
    from cron import next_run
except Exception as e:
    next_run = None; print("import failed:", e)
for c in GOOD:
    n += 1; signal.setitimer(signal.ITIMER_REAL, 1)
    try:
        if c[2] is None:                 # sat-sun runs backwards once names are numbers (6-0): refused, or read as the weekend
            try: good = next_run(c[0], c[1]) == D(2026, 1, 3)
            except ValueError: good = True
        else: good = next_run(c[0], c[1]) == slow(c[1], *c[2:])
    except BaseException: good = False
    signal.setitimer(signal.ITIMER_REAL, 0); ok += good
    if not good: print("wrong:", c[0], c[1])
for e in BAD:
    n += 1; signal.setitimer(signal.ITIMER_REAL, 1)
    try: next_run(e, D(2026, 1, 1)); good = False
    except ValueError: good = True
    except BaseException: good = False
    signal.setitimer(signal.ITIMER_REAL, 0); ok += good
    if not good: print("should be refused:", repr(e))
print(f"CHECKS {ok}/{n}")
