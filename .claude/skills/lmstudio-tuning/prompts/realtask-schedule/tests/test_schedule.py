"""Run with: python3 tests/test_schedule.py  (prints PASS/FAIL per test, exits 1 on any failure)"""
import sys, pathlib, traceback, datetime
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from app import schedule

D = datetime.date
XMAS = {D(2026, 12, 25)}


def test_weekend_skipped():
    assert schedule.next_business_day(D(2026, 12, 11)) == D(2026, 12, 14)   # Fri -> Mon


def test_holiday_skipped():
    assert schedule.next_business_day(D(2026, 12, 24), XMAS) == D(2026, 12, 28)   # Thu -> Mon, Fri is Christmas


def test_add_business_days():
    assert schedule.add_business_days(D(2026, 12, 23), 3, XMAS) == D(2026, 12, 29)


def test_add_zero_days_is_same_day():
    assert schedule.add_business_days(D(2026, 12, 23), 0) == D(2026, 12, 23)


def test_add_negative_raises():
    try:
        schedule.add_business_days(D(2026, 12, 23), -1)
    except ValueError:
        return
    raise AssertionError("expected ValueError for a negative count")


if __name__ == "__main__":
    failed = 0
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            try:
                fn(); print("PASS", name)
            except Exception:
                failed += 1; print("FAIL", name); traceback.print_exc()
    sys.exit(1 if failed else 0)
