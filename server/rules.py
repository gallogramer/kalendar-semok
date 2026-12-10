"""Разбор сообщения в съёмку правилами — без нейросетей, полностью автономно."""
import re
from datetime import date, timedelta

import schedule as sch

WEEKDAYS = {
    0: r"понедельник\w*|пн",
    1: r"вторник\w*|вт",
    2: r"сред[уаы]|ср",
    3: r"четверг\w*|чт",
    4: r"пятниц[уаы]|пт",
    5: r"суббот[уаы]|сб",
    6: r"воскресень[ея]\w*|вс",
}
MONTHS = {
    1: r"январ[яь]|янв", 2: r"феврал[яь]|фев", 3: r"март[а]?|мар", 4: r"апрел[яь]|апр", 5: r"ма[яй]",
    6: r"июн[яь]|июн", 7: r"июл[яь]|июл", 8: r"август[а]?|авг", 9: r"сентябр[яь]|сен",
    10: r"октябр[яь]|окт", 11: r"ноябр[яь]|ноя", 12: r"декабр[яь]|дек",
}
WORD_NUM = {"час": 1, "один": 1, "одну": 1, "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5, "шесть": 6,
            "семь": 7, "восемь": 8, "девять": 9, "десять": 10, "одиннадцать": 11, "двенадцать": 12}

KINDS = [
    (r"свадьб|свадеб", "Свадьба"), (r"лав\s?стори|love\s?story", "Лав-стори"), (r"интервью", "Интервью"),
    (r"подкаст", "Подкаст"), (r"клип", "Клип"), (r"концерт", "Концерт"), (r"репортаж", "Репортаж"),
    (r"предметк|каталог|товар", "Предметка"), (r"портрет", "Портрет"), (r"рилс|reels|контент|сторис", "Контент"),
    (r"мероприяти|ивент|день рожд|др\b|корпоратив|выпускн", "Мероприятие"), (r"бэкстейдж|бекстейдж", "Бэкстейдж"),
    (r"фотосесс|фотосъём|фотосъем|пофоткать|фоткать", "Фотосессия"), (r"видео|ролик|съёмк[ау] видео", "Видео"),
]
GEAR = [
    (r"\b(\d{2,3})\s?мм\b", lambda m: f"{m.group(1)} мм"), (r"\b(\d{2})\s?[-–]\s?(\d{2,3})\b", lambda m: f"{m.group(1)}–{m.group(2)}"),
    (r"(?<![\d:.])\b(35|50|85|105|135)\b(?![\d:.]|\s*(?:мин|час|руб|тыс|чел|%))", lambda m: f"{m.group(1)} мм"),
    (r"полтинник", "50 мм"), (r"софтбокс", "Софтбокс"), (r"\bсвет\b|осветител|лампы|led", "Свет"), (r"вспышк", "Вспышка"),
    (r"стаб|гимбал|ронин|ronin", "Стаб"), (r"петличк|петлич", "Петлички"), (r"рекордер|zoom h", "Рекордер"),
    (r"дрон|квадрик|mavic|мавик", "Дрон"), (r"штатив", "Штатив"), (r"акб|аккумулятор|батаре", "Доп. акб"),
    (r"карт(ы|очки) памят|флешк", "Карты"), (r"отражател", "Отражатель"), (r"\bфон\b|фоны", "Фон"),
    (r"микрофон|пушк[ау]", "Микрофон"), (r"сам[уы]? камер|тушк", "Камера"),
]
PLACE_STOP = {"понедельник", "вторник", "среду", "четверг", "пятницу", "субботу", "воскресенье", "неделе", "неделю",
              "выходных", "выходные", "час", "часа", "часов", "полтора", "пару", "пары", "студии", "студию"}


def _norm(t: str) -> str:
    return t.replace("ё", "е").replace("Ё", "Е")


def _future(d: date, today: date) -> date:
    return d if d >= today else d.replace(year=d.year + 1)


def find_date(text: str, today: date) -> tuple[date | None, tuple[int, int] | None]:
    t = _norm(text.lower())
    m = re.search(r"\b(сегодня|послезавтра|завтра)\b", t)
    if m:
        return today + timedelta(days={"сегодня": 0, "завтра": 1, "послезавтра": 2}[m.group(1)]), m.span()
    m = re.search(r"через\s+(\d+|один|два|три|неделю|две недели)\s*(дн|день|дня|недел)?", t)
    if m:
        w, unit = m.group(1), m.group(2) or ""
        if w in ("неделю", "две недели"):
            n = 7 if w == "неделю" else 14
        else:
            n = WORD_NUM.get(w) or int(w)
            if unit.startswith("недел"):
                n *= 7
        return today + timedelta(days=n), m.span()
    m = re.search(r"\b(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?\b", t)
    if m and 1 <= int(m.group(2)) <= 12 and 1 <= int(m.group(1)) <= 31:
        y = int(m.group(3)) if m.group(3) else today.year
        y = y + 2000 if y < 100 else y
        try:
            d = date(y, int(m.group(2)), int(m.group(1)))
            return (d if m.group(3) else _future(d, today)), m.span()
        except ValueError:
            pass
    for mon, pat in MONTHS.items():
        m = re.search(rf"\b(\d{{1,2}})\s*(?:-?го\s+)?(?:{pat})\w*", t)
        if m:
            try:
                return _future(date(today.year, mon, int(m.group(1))), today), m.span()
            except ValueError:
                pass
    for wd, pat in WEEKDAYS.items():
        m = re.search(rf"(?:\b(в|во|на|эт[уо]т?|следующ\w+|ближайш\w+)\s+)?\b(?:{pat})\b", t)
        if m:
            ahead = (wd - today.weekday()) % 7 or 7
            if re.search(r"следующ", m.group(0)):
                ahead = ahead + 7 if ahead else 7
            return today + timedelta(days=ahead), m.span()
    return None, None


def _hour(h: int, part: str | None, ctx_pm: bool) -> int:
    if part in ("дня", "вечера") and h < 12:
        return h + 12
    if part == "ночи" and h == 12:
        return 0
    if part is None and 1 <= h <= 7 and not ctx_pm:
        return h + 12  # «в 3» — по жизни это 15:00
    return h


def find_time(text: str) -> tuple[str | None, str | None, list[tuple[int, int]]]:
    t = _norm(text.lower())
    spans = []
    part_re = r"(?:\s*(утра|дня|вечера|ночи))?"
    hm = r"(\d{1,2})(?:[:.](\d{2}))?"
    # с 14 до 16 / 14:00–16:30 / с 10 утра до 2 дня
    m = re.search(rf"(?:\bс\s+)?\b{hm}{part_re}\s*(?:до|[-–—])\s*{hm}{part_re}", t)
    if m and (m.group(0).strip().startswith("с") or ":" in m.group(0) or "до" in m.group(0)):
        h1, m1, p1, h2, m2, p2 = m.groups()
        if int(h1) <= 24 and int(h2) <= 24:
            a = _hour(int(h1), p1 or (p2 if p2 in ("утра",) else None), False)
            b = _hour(int(h2), p2, False)
            if b <= a and b + 12 < 24:
                b += 12
            spans.append(m.span())
            return f"{a:02d}:{int(m1 or 0):02d}", f"{b:02d}:{int(m2 or 0):02d}", spans
    m = re.search(rf"\b(?:в|к|на|начало в|старт в|начнем в)\s+{hm}{part_re}(?:\s*час\w*)?{part_re}", t) \
        or re.search(rf"\b(\d{{1,2}}):(\d{{2}})\b(){part_re}", t)
    if m:
        g = m.groups()
        h, mi = int(g[0]), int(g[1] or 0)
        part = next((x for x in g[2:] if x), None)
        if h <= 24 and mi < 60 and not re.match(r"\s*(мм|мин|дн|ч\b|раз|чел|руб|тыс|к\b)", t[m.end():m.end() + 5]):
            spans.append(m.span())
            start = _hour(h, part, False)
            # длительность
            d = re.search(r"на\s+(полтора|пол|\d+(?:[.,]5)?|час|два|две|три|четыре|пять)\s*(час\w*|ч\b)?", t)
            end = None
            if d and (d.group(2) or d.group(1) in ("полтора", "час", "пол")):
                v = d.group(1)
                hours = {"полтора": 1.5, "пол": 0.5, "час": 1}.get(v) or WORD_NUM.get(v) or float(v.replace(",", "."))
                e = start * 60 + mi + int(hours * 60)
                if e < 24 * 60:
                    end = f"{e // 60:02d}:{e % 60:02d}"
            return f"{start:02d}:{mi:02d}", end, spans
    if re.search(r"после пар", t):
        return "after_pairs", None, spans
    return None, None, spans


def find_kind(text: str) -> str:
    t = _norm(text.lower())
    for pat, name in KINDS:
        if re.search(pat, t):
            return name
    return ""


def find_gear(text: str) -> list[str]:
    t = _norm(text.lower())
    out = []
    for pat, name in GEAR:
        for m in re.finditer(pat, t):
            v = name(m) if callable(name) else name
            if v not in out:
                out.append(v)
    return out


def find_place(text: str) -> str:
    m = re.search(r"(?:адрес|место|локаци\w*)\s*[:—-]\s*([^\n.;]+)", text, re.I)
    if m:
        return m.group(1).strip()
    m = re.search(r"\b(?:ул\.?|улица|пр-т|проспект|пер\.?|переулок|наб\.?|набережная|бульвар|шоссе)\s+[^\n,.;]+(?:,?\s*\d+\w*)?", text, re.I)
    if m:
        return m.group(0).strip()
    for m in re.finditer(r"\b(?:на|в|во|у|возле|около)\s+((?:[A-ZА-ЯЁ][\w\-ё]+|«[^»]+»)(?:\s+(?:[A-ZА-ЯЁ][\w\-ё]+|\d+\w*))*)", text):
        cand = m.group(1).strip()
        if cand.split()[0].lower().strip("«»") in PLACE_STOP:
            continue
        if re.fullmatch(r"(?:" + "|".join(MONTHS.values()) + r")\w*", cand.lower()):
            continue
        return cand
    m = re.search(r"\b(?:в|на)\s+(студи[ия]\s+[«\"]?[\w\- ]+[»\"]?|студии|парке\s+\w+|офисе)", text, re.I)
    return m.group(1).strip() if m else ""


def _nominative(word: str, prep: str) -> str:
    """Аней → Аня, Димой → Дима, Иваном → Иван, Марины → Марина, Ани → Аня (грубо, но для имён хватает)."""
    w = word
    if prep in ("с", "со"):
        for a, b in (("ией", "ия"), ("ей", "я"), ("ой", "а"), ("ем", "ь"), ("ом", "")):
            if w.endswith(a) and len(w) > len(a) + 1:
                return w[: -len(a)] + b
    else:
        for a, b in (("ии", "ия"), ("ы", "а"), ("и", "я"), ("а", "")):
            if w.endswith(a) and len(w) > len(a) + 1:
                return w[: -len(a)] + b
    return w


def find_client(text: str, forwarded_from: str | None) -> str:
    m = re.search(r"\b(с|со|для)\s+([A-ZА-ЯЁ][а-яёa-z]+)(?:\s+([A-ZА-ЯЁ][а-яёa-z]+))?", text)
    if m and m.group(2).lower() not in PLACE_STOP:
        names = [_nominative(x, m.group(1).lower()) for x in m.groups()[1:] if x]
        return " ".join(names)
    return forwarded_from or ""


def make_title(kind: str, client: str, text: str) -> str:
    if kind and client:
        return f"{kind} · {client}"
    if kind:
        return kind
    if client:
        return f"Съёмка · {client}"
    words = re.sub(r"\s+", " ", re.sub(r"\[.*?\]", "", text)).strip().split(" ")
    return " ".join(words[:5])[:60] or "Съёмка"


def parse(text: str, forwarded_from: str | None = None, today: date | None = None) -> dict:
    """Возвращает {'shoot': dict|None, 'question': str|None}."""
    today = today or sch.today()
    d, _ = find_date(text, today)
    start, end, _ = find_time(text)
    if start == "after_pairs":
        start = None
        if d:
            ps = sch.pairs_for(d)
            if ps:
                start = ps[-1]["end"]
    kind = find_kind(text)
    client = find_client(text, forwarded_from)
    shoot = {
        "date": d.isoformat() if d else None,
        "start": start, "end": end,
        "title": make_title(kind, client, text),
        "kind": kind, "place": find_place(text), "client": client,
        "gear": find_gear(text), "note": "",
    }
    if forwarded_from:
        shoot["note"] = re.sub(r"\s+", " ", text).strip()[:300]
    if not d:
        return {"shoot": shoot, "question": "Не нашёл дату. Когда съёмка? Напиши, например: «в субботу в 14» или «14.12 в 11»."}
    return {"shoot": shoot, "question": None}


FIELD_PREFIX = {
    r"назв\w*|что": "title", r"тип": "kind", r"мест\w*|адрес|где": "place", r"клиент|заказчик|с кем": "client",
    r"техник\w*|взять|оборуд\w*": "gear", r"коммент\w*|заметк\w*|прим\w*": "note",
}


def apply_fix(draft: dict, text: str) -> dict:
    """Правка черновика: «не в 14, а в 16», «место: Хлебозавод», «добавь стаб», «перенеси на пятницу»."""
    s = dict(draft)
    for pat, field in FIELD_PREFIX.items():
        m = re.match(rf"\s*(?:{pat})\s*[:—-]\s*(.+)", text, re.I | re.S)
        if m:
            v = m.group(1).strip()
            s[field] = [x.strip() for x in re.split(r"[,;]", v) if x.strip()] if field == "gear" else v
            return s
    tail = re.split(r"\bа\s+(?=(в|на|с)\b)", text)[-1] if re.search(r"\bне\b.+\bа\s+(в|на|с)\b", text) else text
    d, _ = find_date(tail, sch.today())
    if d:
        s["date"] = d.isoformat()
    st, en, _ = find_time(tail)
    if st and st != "after_pairs":
        if s.get("start") and s.get("end") and not en:
            a, b = sch.to_min(s["start"]), sch.to_min(s["end"])
            e = sch.to_min(st) + (b - a)
            en = sch.from_min(min(e, 23 * 60 + 59))
        s["start"], s["end"] = st, en or s.get("end")
    g = find_gear(text)
    if g:
        if re.search(r"\b(убери|не надо|без)\b", text, re.I):
            s["gear"] = [x for x in s.get("gear", []) if x not in g]
        else:
            s["gear"] = list(dict.fromkeys((s.get("gear") or []) + g))
    k = find_kind(text)
    if k and not d and not st:
        s["kind"] = k
    p = find_place(tail)
    if p:
        s["place"] = p
    if not (d or st or g or k or p):
        s["note"] = ((s.get("note") or "") + " " + text).strip()
    return s
