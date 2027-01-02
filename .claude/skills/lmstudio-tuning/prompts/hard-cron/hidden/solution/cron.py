import re
from datetime import datetime, timedelta

MONTHS = "jan feb mar apr may jun jul aug sep oct nov dec".split()
DAYS = "sun mon tue wed thu fri sat".split()
SHORT = {"@hourly": "0 * * * *", "@daily": "0 0 * * *", "@weekly": "0 0 * * 0", "@monthly": "0 0 1 * *", "@yearly": "0 0 1 1 *"}


def _value(text, lo, hi, names, base):
    if text.lower() in names: return names.index(text.lower()) + base
    if not re.fullmatch(r"[0-9]+", text) or not lo <= int(text) <= hi: raise ValueError(f"bad value {text!r}")
    return int(text)


def _field(text, lo, hi, names=(), base=0):
    out = set()
    for part in text.split(","):
        body, slash, step = part.partition("/")
        if slash and (not re.fullmatch(r"[0-9]+", step) or int(step) == 0): raise ValueError(f"bad step {part!r}")
        a, dash, b = body.partition("-")
        if body == "*": first, last = lo, (6 if hi == 7 else hi)
        else:
            first = _value(a, lo, hi, names, base)
            last = _value(b, lo, hi, names, base) if dash else (hi if slash else first)
        if first > last: raise ValueError(f"backwards range {part!r}")
        out.update(range(first, last + 1, int(step) if slash else 1))
    return out


def next_run(expr, after):
    f = SHORT.get(expr.strip().lower(), expr).split()
    if len(f) != 5: raise ValueError("five fields are needed")
    mins, hours = sorted(_field(f[0], 0, 59)), sorted(_field(f[1], 0, 23))
    dom, months = _field(f[2], 1, 31), _field(f[3], 1, 12, MONTHS, 1)
    dow = {d % 7 for d in _field(f[4], 0, 7, DAYS)}
    either = f[2][0] != "*" and f[4][0] != "*"
    start = after.replace(second=0, microsecond=0) + timedelta(minutes=1)
    day = datetime(start.year, start.month, start.day)
    for _ in range(366 * 41):
        a, b = day.day in dom, (day.weekday() + 1) % 7 in dow
        if day.month in months and (a or b if either else a and b):
            for h in hours:
                for m in mins:
                    t = day.replace(hour=h, minute=m)
                    if t >= start: return t
        day += timedelta(days=1)
    raise ValueError("this schedule never runs")
