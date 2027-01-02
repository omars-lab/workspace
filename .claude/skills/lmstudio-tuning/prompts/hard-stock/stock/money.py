def line_total(unit_price, qty, discount_pct=0):
    """Cents for one order line after its discount."""
    return round(unit_price * (100 - discount_pct) / 100) * qty
