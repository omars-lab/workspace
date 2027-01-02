import os, sys
from datetime import date
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from stock.warehouse import Warehouse

T = date(2026, 6, 1)
w = Warehouse()
w.receive("tea", 5, 100)
w.receive("tea", 5, 200, date(2026, 7, 1))
assert w.ship([("tea", 5, 500, 0)], T) == (2500, 1000), "the batch that expires ships before the one that does not"
r = w.reserve("tea", 3, T)
assert w.ship([("tea", 3, 500, 0)], T, reservation=r) == (1500, 300), "a reservation can be shipped"
assert w.available("tea", T) == 2
print("ok")
