from app.parse import read_rows


def totals_by_category(csv_text):
    """Sum the amounts per category, rounded to cents."""
    totals = {}
    for category, amount in read_rows(csv_text):
        totals[category] = totals.get(category, 0) + amount
    return {k: round(v, 2) for k, v in totals.items()}
