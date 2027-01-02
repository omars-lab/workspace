# stock: a small warehouse

The code in `stock/` breaks some of the rules below. Find and fix every break. Keep the function names and
arguments. `tests/test_stock.py` shows two of the breaks; your work is also checked on cases you cannot see.

1. **Money** is whole cents. A percentage discount is rounded half up, per order line, after multiplying by the quantity.
2. **Receiving** stock adds a batch: a quantity, a unit cost and an optional expiry date. Quantities must be above zero, or `ValueError`.
3. **Shipping** takes from the batch that expires first. Batches with no expiry come last. Batches with the same expiry go in the order they arrived. A batch that has expired (expiry date before today) is never shipped; one that expires today still is.
4. **All or nothing:** if an order cannot be filled completely, `ShortStock` is raised and nothing changes, for any item in the order. The same item may appear on several lines of one order.
5. **Reservations** hold stock for a customer: `available` leaves them out. Shipping with that reservation's id uses it up; shipping without it must not touch reserved stock. Cancelling gives it back. Cancelling twice, or an unknown id, raises `KeyError`.
6. **Cost of goods** is the sum of the unit costs of the units really shipped.
7. **Snapshots:** `snapshot()` returns the state; later changes to the warehouse must not change it, and `restore()` can be used with the same snapshot more than once.
