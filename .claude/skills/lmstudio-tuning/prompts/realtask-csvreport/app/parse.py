import csv
import io


def parse_amount(text):
    """Turn an amount like '1200.50' into a float."""
    return float(text)


def read_rows(csv_text):
    """Yield (category, amount) for each data row of the CSV text."""
    for row in csv.reader(io.StringIO(csv_text)):
        category, amount = row[0], row[1]
        yield category, parse_amount(amount)
