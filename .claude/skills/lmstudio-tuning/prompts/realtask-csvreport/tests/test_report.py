"""Run with: python3 tests/test_report.py  (prints PASS/FAIL per test, exits 1 on any failure)"""
import sys, pathlib, traceback
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from app.report import totals_by_category
from app.parse import parse_amount

CSV = 'category,amount\nfood,12.50\nrent,"1,200.00"\nfood,7.25\n\ntravel,  30 \n'


def test_header_is_skipped():
    assert "category" not in totals_by_category(CSV)


def test_totals():
    assert totals_by_category(CSV) == {"food": 19.75, "rent": 1200.0, "travel": 30.0}


def test_thousands_separator():
    assert parse_amount("1,200.00") == 1200.0


def test_blank_lines_ignored():
    assert totals_by_category("category,amount\n\nfood,1\n\n") == {"food": 1.0}


if __name__ == "__main__":
    failed = 0
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            try:
                fn(); print("PASS", name)
            except Exception:
                failed += 1; print("FAIL", name); traceback.print_exc()
    sys.exit(1 if failed else 0)
