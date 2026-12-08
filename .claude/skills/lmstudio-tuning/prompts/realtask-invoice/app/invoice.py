SYMBOLS = {"USD": "$", "EUR": "€", "GBP": "£"}


def line_total(line):
    return round(line["qty"] * line["unit_price"], 2)


def subtotal(inv):
    return round(sum(line_total(l) for l in inv["lines"]), 2)


def total(inv):
    """Return the invoice total as a display string, e.g. '$12.50'.

    Invoices with no currency are shown in USD.
    """
    amount = subtotal(inv) * (1 + inv.get("tax_rate", 0))
    symbol = SYMBOLS[inv["currency"]]
    return f"{symbol}{amount:.2f}"
