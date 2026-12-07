"""Run with: python3 tests/test_invoice.py  (prints PASS/FAIL per test, exits 1 on any failure)"""
import sys, pathlib, traceback
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from lib.invoice import total, subtotal


def inv(**kw):
    base = {"lines": [{"qty": 2, "unit_price": 5.0}, {"qty": 1, "unit_price": 2.5}]}
    base.update(kw)
    return base


def test_subtotal():
    assert subtotal(inv()) == 12.5


def test_total_eur_with_tax():
    assert total(inv(currency="EUR", tax_rate=0.2)) == "€15.00"


def test_total_no_currency():
    assert total(inv()) == "$12.50"


def test_total_unknown_currency_raises():
    try:
        total(inv(currency="XYZ"))
    except ValueError:
        return
    raise AssertionError("expected ValueError for an unknown currency")


if __name__ == "__main__":
    failed = 0
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            try:
                fn(); print("PASS", name)
            except Exception:
                failed += 1; print("FAIL", name); traceback.print_exc()
    sys.exit(1 if failed else 0)
