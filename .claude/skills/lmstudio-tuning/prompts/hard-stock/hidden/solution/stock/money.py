def line_total(unit_price, qty, discount_pct=0):
    """Cents for one order line after its discount."""
    return (unit_price * qty * (100 - discount_pct) + 50) // 100
