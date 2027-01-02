from .batches import Batch, take, usable
from .money import line_total


class ShortStock(Exception):
    pass


class Warehouse:
    def __init__(self):
        self.items = {}
        self.reservations = {}
        self._next = 1

    def receive(self, item, qty, unit_cost, expires=None):
        if qty < 0:
            raise ValueError("quantity must be above zero")
        self.items.setdefault(item, []).append(Batch(qty, unit_cost, expires))

    def on_hand(self, item, today):
        return sum(b.qty for b in usable(self.items.get(item, []), today))

    def available(self, item, today):
        held = sum(q for i, q in self.reservations.values() if i == item)
        return self.on_hand(item, today) - held

    def reserve(self, item, qty, today):
        if qty > self.on_hand(item, today):
            raise ShortStock(item)
        rid = len(self.reservations) + 1
        self.reservations[rid] = (item, qty)
        return rid

    def cancel(self, rid):
        self.reservations.pop(rid, None)

    def ship(self, lines, today, reservation=None):
        """lines: (item, qty, unit_price, discount_pct). Returns (revenue, cost of goods) in cents."""
        for item, qty, _, _ in lines:
            if qty > self.available(item, today):
                raise ShortStock(item)
        revenue = cost = 0
        for item, qty, price, pct in lines:
            cost += take(self.items[item], qty, today)
            revenue += line_total(price, qty, pct)
        if reservation is not None:
            self.reservations.pop(reservation)
        return revenue, cost

    def snapshot(self):
        return {"items": dict(self.items), "reservations": dict(self.reservations), "next": self._next}

    def restore(self, snap):
        self.items = snap["items"]
        self.reservations = snap["reservations"]
        self._next = snap["next"]
