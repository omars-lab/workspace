import datetime


def is_business_day(day, holidays=()):
    """True on Monday to Friday."""
    return day.weekday() < 5


def next_business_day(day, holidays=()):
    """The first business day after `day`."""
    day = day + datetime.timedelta(days=1)
    while not is_business_day(day, holidays):
        day = day + datetime.timedelta(days=1)
    return day
