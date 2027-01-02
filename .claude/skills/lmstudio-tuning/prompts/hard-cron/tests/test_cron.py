import os, sys
from datetime import datetime as D
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from cron import next_run

assert next_run("*/15 * * * *", D(2026, 5, 1, 10, 7)) == D(2026, 5, 1, 10, 15)
assert next_run("0 9 * * mon-fri", D(2026, 5, 1, 9, 0)) == D(2026, 5, 4, 9, 0)
assert next_run("@daily", D(2026, 12, 31, 23, 59, 30)) == D(2027, 1, 1)
try: next_run("61 * * * *", D(2026, 1, 1)); raise SystemExit("61 must be refused")
except ValueError: pass
print("ok")
