"""Пары, окна между ними и пересечения съёмок с парами."""
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import db

TZ = ZoneInfo("Europe/Moscow")
DAYS_SHORT = ["пн", "вт", "ср", "чт", "пт", "сб", "вс"]
DAYS_FULL = ["понедельник", "вторник", "среда", "четверг", "пятница", "суббота", "воскресенье"]
MONTHS = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа",
          "сентября", "октября", "ноября", "декабря"]


def now() -> datetime:
    return datetime.now(TZ)


def today() -> date:
    return now().date()


def human_date(d: date) -> str:
    return f"{DAYS_SHORT[d.weekday()]}, {d.day} {MONTHS[d.month - 1]}"


def to_min(hhmm: str | None) -> int | None:
    if not hhmm:
        return None
    h, m = hhmm.split(":")[:2]
    return int(h) * 60 + int(m)


def from_min(m: int) -> str:
    return f"{m // 60:02d}:{m % 60:02d}"


def pairs_for(d: date) -> list[dict]:
    """Пары в этот день: [{n, start, end}]."""
    bells = db.get("bells", db.DEFAULT_BELLS)
    week = db.get("week", db.DEFAULT_WEEK)
    nums = week.get(str(d.isoweekday()), [])
    out = []
    for n in sorted(nums):
        if 1 <= n <= len(bells):
            s, e = bells[n - 1]
            out.append({"n": n, "start": s, "end": e})
    return out


def shoot_span(s: dict) -> tuple[int, int] | None:
    a = to_min(s.get("start"))
    if a is None:
        return None
    b = to_min(s.get("end")) or a + 120  # без конца считаем 2 часа
    return a, b


def edit_span(s: dict) -> tuple[int, int] | None:
    a = to_min(s.get("edit_start"))
    if a is None:
        return None
    return a, to_min(s.get("edit_end")) or a + 180


def conflicts(s: dict) -> list[dict]:
    """Какие пары задевает съёмка."""
    span = shoot_span(s)
    if not span:
        return []
    d = date.fromisoformat(s["date"])
    a, b = span
    return [p for p in pairs_for(d) if a < to_min(p["end"]) and to_min(p["start"]) < b]


def free_windows(d: date, day_start="08:00", day_end="23:00", min_len=40) -> list[tuple[str, str]]:
    """Свободные окна дня с учётом пар и съёмок."""
    busy = [(to_min(p["start"]), to_min(p["end"])) for p in pairs_for(d)]
    for s in db.list_shoots(d.isoformat(), d.isoformat()):
        sp = shoot_span(s)
        if sp:
            busy.append(sp)
    for s in db.edits_on(d.isoformat()):
        sp = edit_span(s)
        if sp:
            busy.append(sp)
    busy.sort()
    cur, end = to_min(day_start), to_min(day_end)
    out = []
    for a, b in busy:
        if a - cur >= min_len:
            out.append((from_min(cur), from_min(a)))
        cur = max(cur, b)
    if end - cur >= min_len:
        out.append((from_min(cur), from_min(end)))
    return out


def week_text() -> str:
    """Расписание пар по дням — для бота."""
    week = db.get("week", db.DEFAULT_WEEK)
    bells = db.get("bells", db.DEFAULT_BELLS)
    lines = []
    for i, name in enumerate(DAYS_SHORT, start=1):
        nums = week.get(str(i), [])
        if nums:
            first, last = bells[min(nums) - 1][0], bells[max(nums) - 1][1]
            lines.append(f"{name}: пары {', '.join(map(str, nums))} ({first}–{last})")
        else:
            lines.append(f"{name}: пар нет")
    return "\n".join(lines)


def parse_pairs_command(text: str) -> dict | None:
    """«пн 1-3, вт 2 4, ср -, сб 1» → {"1":[1,2,3], "2":[2,4], "3":[], "6":[1]}. Остальные дни не трогает."""
    import re
    text = text.lower().replace("—", "-").replace("–", "-")
    found = {}
    for m in re.finditer(r"(пн|вт|ср|чт|пт|сб|вс)[а-я]*\s*([0-9,\s\-]*|нет|-)", text):
        day = DAYS_SHORT.index(m.group(1)) + 1
        spec = m.group(2).strip()
        nums = set()
        for a, b in re.findall(r"(\d)\s*-\s*(\d)", spec):
            nums.update(range(int(a), int(b) + 1))
        spec_wo = re.sub(r"\d\s*-\s*\d", " ", spec)
        nums.update(int(x) for x in re.findall(r"\d", spec_wo))
        found[str(day)] = sorted(n for n in nums if 1 <= n <= 7)
    return found or None


def date_range(a: date, b: date):
    d = a
    while d <= b:
        yield d
        d += timedelta(days=1)
