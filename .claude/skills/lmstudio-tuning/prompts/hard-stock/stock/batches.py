from dataclasses import dataclass
from datetime import date
from typing import Optional


@dataclass
class Batch:
    qty: int
    unit_cost: int
    expires: Optional[date] = None


def usable(batches, today):
    return [b for b in batches if b.expires is None or b.expires > today]


def pick_order(batches, today):
    """Batches in the order they should be shipped."""
    return sorted(usable(batches, today), key=lambda b: (b.expires or date.min, b.qty))


def take(batches, qty, today):
    """Remove qty units, first to expire first. Returns what they cost."""
    cost = 0
    for b in pick_order(batches, today):
        n = min(qty, b.qty)
        b.qty -= n
        qty -= n
        cost += b.unit_cost * n
        if qty == 0:
            break
    for b in batches:
        if b.qty == 0:
            batches.remove(b)
    return cost
