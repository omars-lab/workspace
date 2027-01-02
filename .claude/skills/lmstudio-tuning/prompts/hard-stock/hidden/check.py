"""One check per rule case in README.md. Prints CHECKS passed/total."""
import copy, os, sys
from datetime import date
sys.path.insert(0, os.getcwd())
T, D = date(2026, 6, 1), date
checks = []
def check(f): checks.append(f); return f
def raises(exc, f):
    try: f()
    except exc: return True
    return False
def W(*batches):
    w = Warehouse()
    for b in batches: w.receive(*b)
    return w

@check
def half_up(): return line_total(25, 1, 50) == 13 and line_total(5, 1, 50) == 3
@check
def discount_after_quantity(): return line_total(33, 3, 10) == 89 and line_total(199, 7, 15) == 1184
@check
def no_discount(): return line_total(199, 3) == 597
@check
def receive_zero(): return raises(ValueError, lambda: W(("a", 0, 1))) and raises(ValueError, lambda: W(("a", -1, 1)))
@check
def expires_today_ships(): return W(("a", 2, 7, T)).ship([("a", 2, 10, 0)], T) == (20, 14)
@check
def expired_never(): return raises(ShortStock, lambda: W(("a", 2, 7, D(2026, 5, 31))).ship([("a", 1, 10, 0)], T))
@check
def no_expiry_last(): return W(("a", 1, 1), ("a", 1, 50, D(2027, 1, 1))).ship([("a", 1, 9, 0)], T)[1] == 50
@check
def same_expiry_by_arrival(): return W(("a", 5, 10, D(2026, 7, 1)), ("a", 2, 99, D(2026, 7, 1))).ship([("a", 2, 1, 0)], T)[1] == 20
@check
def no_expiry_by_arrival(): return W(("a", 5, 10), ("a", 2, 99)).ship([("a", 2, 1, 0)], T)[1] == 20
@check
def across_batches(): return W(("a", 2, 10), ("a", 2, 20), ("a", 2, 30)).ship([("a", 5, 1, 0)], T)[1] == 90
@check
def all_or_nothing():
    w = W(("a", 5, 10), ("b", 1, 10))
    return raises(ShortStock, lambda: w.ship([("a", 5, 1, 0), ("b", 2, 1, 0)], T)) and w.on_hand("a", T) == 5
@check
def same_item_twice():
    w = W(("a", 5, 10))
    return raises(ShortStock, lambda: w.ship([("a", 3, 1, 0), ("a", 3, 1, 0)], T)) and w.on_hand("a", T) == 5
@check
def unknown_item(): return raises(ShortStock, lambda: W().ship([("zz", 1, 1, 0)], T))
@check
def cannot_ship_reserved():
    w = W(("a", 5, 10)); w.reserve("a", 4, T)
    return raises(ShortStock, lambda: w.ship([("a", 2, 1, 0)], T)) and w.on_hand("a", T) == 5
@check
def cannot_reserve_twice():
    w = W(("a", 5, 10)); w.reserve("a", 4, T)
    return raises(ShortStock, lambda: w.reserve("a", 2, T))
@check
def ship_all_with_reservation():
    w = W(("a", 5, 10)); r = w.reserve("a", 5, T)
    return w.ship([("a", 5, 1, 0)], T, reservation=r) == (5, 50) and w.available("a", T) == 0 and not w.reservations
@check
def reservation_keeps_others():
    w = W(("a", 5, 10)); r = w.reserve("a", 2, T); w.reserve("a", 3, T)
    return raises(ShortStock, lambda: w.ship([("a", 3, 1, 0)], T, reservation=r)) and w.on_hand("a", T) == 5 and len(w.reservations) == 2
@check
def ids_not_reused():
    w = W(("a", 9, 10)); r1 = w.reserve("a", 1, T); r2 = w.reserve("a", 1, T); w.cancel(r1); r3 = w.reserve("a", 1, T)
    return r3 != r2 and w.available("a", T) == 7
@check
def cancel_gives_back():
    w = W(("a", 5, 10)); r = w.reserve("a", 2, T); w.cancel(r)
    return w.available("a", T) == 5 and raises(KeyError, lambda: w.cancel(r)) and raises(KeyError, lambda: w.cancel(99))
@check
def unknown_reservation_changes_nothing():
    w = W(("a", 5, 10))
    return raises(KeyError, lambda: w.ship([("a", 1, 1, 0)], T, reservation=42)) and w.on_hand("a", T) == 5
@check
def many_empty_batches():
    w = W(*[("a", 1, 10)] * 6); w.ship([("a", 4, 1, 0)], T)
    return len(w.items["a"]) == 2 and w.on_hand("a", T) == 2
@check
def snapshot_is_separate():
    w = W(("a", 5, 10)); s = w.snapshot(); before = copy.deepcopy(s); w.ship([("a", 3, 1, 0)], T); w.receive("a", 9, 1)
    w.restore(s); return w.on_hand("a", T) == 5 and s == before
@check
def restore_twice():
    w = W(("a", 5, 10)); s = w.snapshot(); w.restore(s); w.ship([("a", 3, 1, 0)], T); w.reserve("a", 1, T); w.restore(s)
    return w.on_hand("a", T) == 5 and w.available("a", T) == 5

ok = 0
try:
    from stock.money import line_total
    from stock.warehouse import ShortStock, Warehouse
except Exception as e: print("import failed:", e)
for f in checks:
    try: good = bool(f())
    except BaseException as e: good = False
    ok += good
    if not good: print("wrong:", f.__name__)
print(f"CHECKS {ok}/{len(checks)}")
