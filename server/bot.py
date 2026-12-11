"""Телеграм-бот календаря съёмок. Без ИИ и без угадывания: всё выбирается кнопками,
а присланный или пересланный текст становится комментарием к съёмке."""
import asyncio
import os
import time
from datetime import date, timedelta

from aiogram import Bot, Dispatcher, F, Router
from aiogram.filters import Command, CommandStart
from aiogram.types import (BotCommand, CallbackQuery, InlineKeyboardButton as B, InlineKeyboardMarkup,
                           KeyboardButton, Message, ReplyKeyboardMarkup)

import db
import weather
import schedule as sch

router = Router()
PUBLIC_URL = os.environ.get("PUBLIC_URL", "").rstrip("/")

def kinds() -> list[str]:
    """Типы съёмок — общий список с приложением (Настройки → Типы съёмок)."""
    return db.get("kinds", db.DEFAULT_KINDS) or db.DEFAULT_KINDS


def gear_park() -> list[str]:
    """Техника Славы — общий список с приложением (Настройки → Моя техника)."""
    return db.get("gear_park", db.DEFAULT_GEAR) or db.DEFAULT_GEAR


def prep_list() -> list[str]:
    """Что проверить накануне каждой съёмки — общий список с приложением (Настройки → Подготовка)."""
    return db.get("prep", db.DEFAULT_PREP) or []


def gear_name(x: str) -> str:
    """«Аккумулятор ×4» → «Аккумулятор»."""
    a, sep, n = x.rpartition(" ×")
    return a if sep and n.isdigit() else x


def prep_for(s: dict) -> list[str]:
    """Пункты подготовки, нужные этой съёмке: без привязки — всегда, с привязкой — если берёшь эту технику."""
    rules = db.get("prep_for", {}) or {}
    taken = {gear_name(g).lower() for g in s.get("gear") or []}
    return [p for p in prep_list() if not rules.get(p) or any(t.lower() in taken for t in rules[p])]


def checklist(s: dict) -> list[str]:
    """Сборы на съёмку: сначала техника этой съёмки (с количеством), потом нужная ей подготовка."""
    out = []
    for x in list(s.get("gear") or []) + prep_for(s):
        if x not in out:
            out.append(x)
    return out


def checklist_text(s: dict) -> str:
    items, done = checklist(s), set(s.get("checked") or [])
    n = sum(1 for x in items if x in done)
    when = sch.human_date(date.fromisoformat(s["date"])) + (f", {s['start']}" if s.get("start") else "")
    head = f"🎒 <b>Сборы: {s['title']}</b>\n🗓 {when}" + (f"\n📍 {s['place']}" if s.get("place") else "")
    tail = "\n\n✅ Всё собрано!" if items and n == len(items) else f"\n\nСобрано {n} из {len(items)}. Нажимай, что готово."
    return head + tail


def kb_checklist(s: dict):
    done = set(s.get("checked") or [])
    gear = set(s.get("gear") or [])
    rows = [[B(text=("✅ " if x in done else "⬜ ") + x, callback_data=f"ck:{s['id']}:{i}")]
            for i, x in enumerate(checklist(s))]
    return InlineKeyboardMarkup(inline_keyboard=rows)


DURS = [(30, "30 мин"), (60, "1 ч"), (90, "1,5 ч"), (120, "2 ч"), (180, "3 ч"), (240, "4 ч"),
        (360, "6 ч"), (0, "без конца")]
MONTHS = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь",
          "Октябрь", "Ноябрь", "Декабрь"]
WD = ["пн", "вт", "ср", "чт", "пт", "сб", "вс"]

MENU = ReplyKeyboardMarkup(keyboard=[[KeyboardButton(text="➕ Съёмка")],
                                     [KeyboardButton(text="📅 Сегодня"), KeyboardButton(text="Завтра"),
                                      KeyboardButton(text="🗓 Неделя"), KeyboardButton(text="🎓 Пары")]],
                           resize_keyboard=True, is_persistent=True)

# черновик на каждый чат: {"d": dict, "edit_id": int|None, "step": str, "await": str|None,
#                          "half": bool, "chain": bool, "msg": int|None, "ts": float}
pending: dict[int, dict] = {}


def owner_ok(m: Message | CallbackQuery) -> bool:
    owner = db.get("owner_id")
    uid = m.from_user.id
    if owner is None:
        db.put("owner_id", uid)
        return True
    return owner == uid


def make_title(d: dict) -> str:
    kind, client = d.get("kind") or "", d.get("client") or ""
    if kind and client:
        return f"{kind} · {client}"
    if kind or client:
        return kind or client
    note = (d.get("note") or "").strip().split("\n")[0]
    return (note[:32] + "…") if len(note) > 33 else (note or "Съёмка")


def card(s: dict, with_id=True) -> str:
    lines = [f"📷 <b>{s.get('title') or make_title(s)}</b>" + (f"  <i>#{s['id']}</i>" if with_id and s.get("id") else "")]
    if s.get("date"):
        when = sch.human_date(date.fromisoformat(s["date"]))
        if s.get("start"):
            when += f", {s['start']}" + (f"–{s['end']}" if s.get("end") else "")
        lines.append(f"🗓 {when}")
    if s.get("kind") and s["kind"] != (s.get("title") or make_title(s)):
        lines.append(f"🎬 {s['kind']}")
    if s.get("place") or s.get("venue"):
        where = s.get("place") or ""
        v = {"in": "в помещении", "out": "на улице"}.get(s.get("venue") or "")
        lines.append(("🏠 " if s.get("venue") == "in" else "🌳 " if s.get("venue") == "out" else "📍 ")
                     + ", ".join(x for x in (where, v) if x))
    if s.get("venue") == "out" and s.get("date"):
        w = weather.forecast(s["date"], s.get("start"), s.get("place", ""))
        if w:
            lines.append(f"🌦 Погода на {w['hour']}: {w['text']}")
    if s.get("client"):
        lines.append(f"👤 {s['client']}")
    if s.get("grp"):
        lines.append(f"🗂 Группа: {s['grp']}")
    if s.get("gear"):
        lines.append("🎒 " + ", ".join(s["gear"]))
    if s.get("note"):
        lines.append(f"📝 {s['note']}")
    if s.get("edit_date"):
        ed = sch.human_date(date.fromisoformat(s["edit_date"]))
        if s.get("edit_start"):
            a, b = sch.edit_span(s)
            ed += f", {s['edit_start']}–{sch.from_min(min(b, 23 * 60 + 59))}"
        lines.append(f"✂️ Монтаж: {ed}")
    if s.get("deadline"):
        dl = date.fromisoformat(s["deadline"])
        left = (dl - sch.today()).days
        tail = "сегодня" if left == 0 else ("просрочен" if left < 0 else f"через {left} дн.")
        lines.append(f"🔴 Сдать до {sch.human_date(dl)} ({tail})")
        if s.get("edit_date") and s["edit_date"] > s["deadline"]:
            lines.append("⚠️ Монтаж позже дедлайна")
    if s.get("date"):
        cf = sch.conflicts(s)
        if cf:
            lines.append("⚠️ Попадает на " + ", ".join(f"{p['n']} пару ({p['start']}–{p['end']})" for p in cf))
    return "\n".join(lines)


def day_text(d: date) -> str:
    out = [f"<b>{sch.human_date(d).capitalize()}</b>"]
    items = []
    for p in sch.pairs_for(d):
        items.append((sch.to_min(p["start"]), f"  {p['start']}–{p['end']} · {p['n']} пара"))
    for s in db.list_shoots(d.isoformat(), d.isoformat()):
        t = s.get("start") or ""
        span = f"{t}–{s['end']}" if t and s.get("end") else (t or "весь день")
        extra = f" · {s['place']}" if s.get("place") else ""
        items.append((sch.to_min(t) if t else -1, f"📷 {span} · <b>{s['title']}</b>{extra}"))
    for s in db.edits_on(d.isoformat()):
        sp = sch.edit_span(s)
        span = f"{s['edit_start']}–{sch.from_min(min(sp[1], 23 * 60 + 59))}" if sp else "весь день"
        items.append((sp[0] if sp else -1, f"✂️ {span} · монтаж <b>{s['title']}</b>"))
    for s in db.deadlines_on(d.isoformat()):
        items.append((-2, f"🔴 сдать <b>{s['title']}</b>"))
    items.sort()
    out += [x for _, x in items] or ["  свободно"]
    return "\n".join(out)


# ---------- команды ----------

@router.message(CommandStart())
async def start(m: Message):
    if not owner_ok(m):
        return await m.answer("Это личный бот.")
    await m.answer(
        "Привет! Я веду твой календарь съёмок. Ничего не угадываю — всё выбираешь сам кнопками.\n\n"
        "• «➕ Съёмка» — дата → время → длительность → тип → техника → комментарий\n"
        "• Напиши или перешли любое сообщение — оно станет комментарием, а дальше те же кнопки\n\n"
        "/day — сегодня, /tomorrow — завтра, /week — неделя, /free — свободные окна\n"
        "/pairs — расписание пар\n"
        "/link — подписка для Календаря айфона и ключ для приложения",
        reply_markup=MENU)


@router.message(Command("day", "today"))
@router.message(F.text == "📅 Сегодня")
async def cmd_day(m: Message):
    if owner_ok(m):
        await m.answer(day_text(sch.today()), parse_mode="HTML", reply_markup=MENU)


@router.message(Command("tomorrow"))
@router.message(F.text == "Завтра")
async def cmd_tomorrow(m: Message):
    if owner_ok(m):
        await m.answer(day_text(sch.today() + timedelta(days=1)), parse_mode="HTML")


@router.message(Command("week"))
@router.message(F.text == "🗓 Неделя")
async def cmd_week(m: Message):
    if not owner_ok(m):
        return
    t = sch.today()
    await m.answer("\n\n".join(day_text(t + timedelta(days=i)) for i in range(7)), parse_mode="HTML")


@router.message(Command("free"))
async def cmd_free(m: Message):
    if not owner_ok(m):
        return
    t = sch.today()
    lines = []
    for i in range(7):
        d = t + timedelta(days=i)
        w = sch.free_windows(d, day_start="09:00" if i else max("09:00", sch.now().strftime("%H:%M")))
        lines.append(f"<b>{sch.human_date(d)}</b>: " + (", ".join(f"{a}–{b}" for a, b in w) or "занято"))
    await m.answer("\n".join(lines), parse_mode="HTML")


def kb_pairs() -> InlineKeyboardMarkup:
    week = db.get("week", db.DEFAULT_WEEK)
    n = len(db.get("bells", db.DEFAULT_BELLS))
    rows = [[B(text="", callback_data="p:x")] + [B(text=f"{i}", callback_data="p:x") for i in range(1, n + 1)]]
    rows[0][0] = B(text="пара →", callback_data="p:x")
    for wd in range(1, 7):
        on = set(week.get(str(wd), []))
        rows.append([B(text=WD[wd - 1], callback_data=f"p:d:{wd}")] +
                    [B(text="✅" if i in on else "·", callback_data=f"p:t:{wd}:{i}") for i in range(1, n + 1)])
    rows.append([B(text="Готово", callback_data="p:ok")])
    return InlineKeyboardMarkup(inline_keyboard=rows)


def pairs_text() -> str:
    bells = db.get("bells", db.DEFAULT_BELLS)
    b = "  ".join(f"{i}) {s}–{e}" for i, (s, e) in enumerate(bells, 1))
    return (f"<b>Пары по дням</b> — нажимай клетки, ✅ = есть пара. Нажатие на день — весь день вкл/выкл.\n\n"
            f"<i>{b}</i>\n\n{sch.week_text()}")


@router.message(Command("pairs"))
@router.message(F.text == "🎓 Пары")
async def cmd_pairs(m: Message):
    if not owner_ok(m):
        return
    arg = (m.text or "").split(maxsplit=1)
    if len(arg) > 1 and arg[0].startswith("/"):
        upd = sch.parse_pairs_command(arg[1])
        if upd:
            week = db.get("week", db.DEFAULT_WEEK)
            week.update(upd)
            db.put("week", week)
    await m.answer(pairs_text(), parse_mode="HTML", reply_markup=kb_pairs())


@router.callback_query(F.data.startswith("p:"))
async def cb_pairs(c: CallbackQuery):
    if not owner_ok(c):
        return
    parts = c.data.split(":")
    if parts[1] == "x":
        return await c.answer()
    if parts[1] == "ok":
        await c.message.edit_text(f"<b>Пары сохранены</b>\n\n{sch.week_text()}", parse_mode="HTML")
        await c.message.answer("Поменять — кнопка «🎓 Пары» внизу.", reply_markup=MENU)
        return await c.answer("Сохранено")
    week = db.get("week", db.DEFAULT_WEEK)
    n = len(db.get("bells", db.DEFAULT_BELLS))
    wd = parts[2]
    cur = set(week.get(wd, []))
    if parts[1] == "d":
        cur = set() if cur else set(range(1, n + 1))
    else:
        i = int(parts[3])
        cur ^= {i}
    week[wd] = sorted(cur)
    db.put("week", week)
    try:
        await c.message.edit_text(pairs_text(), parse_mode="HTML", reply_markup=kb_pairs())
    except Exception:
        pass
    await c.answer()


@router.message(Command("link"))
async def cmd_link(m: Message):
    if not owner_ok(m):
        return
    tok = db.get("api_token")
    if not PUBLIC_URL:
        return await m.answer("Адрес сервера ещё не настроен.")
    ics = f"{PUBLIC_URL}/cal/{tok}.ics"
    await m.answer(
        "<b>Календарь айфона</b>: Настройки → Приложения → Календарь → Учётные записи → "
        "Новая учётная запись → Другое → Подписной календарь, вставь:\n"
        f"<code>{ics.replace('https://', '')}</code>\n\n"
        f"<b>Для приложения</b> — нажми кнопку ниже на айфоне, где стоит «Съёмки». "
        f"Или вручную: сервер <code>{PUBLIC_URL}</code>, ключ <code>{tok}</code>",
        parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup(inline_keyboard=[[
            B(text="📲 Подключить приложение", url=f"{PUBLIC_URL}/connect/{tok}")]]))


# ---------- мастер съёмки на кнопках ----------

def _rows(btns, n):
    return [btns[i:i + n] for i in range(0, len(btns), n)]


def _nav(st) -> list:
    row = [B(text="✖️ Отмена", callback_data="w:drop")]
    if not st["chain"]:
        row.insert(0, B(text="‹ Назад", callback_data="w:s:final"))
    return [row]


def kb_date(st, month: str | None = None):
    t = sch.today()
    if month:  # сетка месяца
        y, mo = map(int, month.split("-"))
        first = date(y, mo, 1)
        nxt = date(y + (mo == 12), mo % 12 + 1, 1)
        prev = (first - timedelta(days=1)).replace(day=1)
        rows = [[B(text="‹", callback_data=f"w:m:{prev:%Y-%m}"),
                 B(text=f"{MONTHS[mo - 1]} {y}", callback_data="w:x"),
                 B(text="›", callback_data=f"w:m:{nxt:%Y-%m}")],
                [B(text=w, callback_data="w:x") for w in WD]]
        cells = [B(text=" ", callback_data="w:x")] * first.weekday()
        d = first
        while d < nxt:
            mark = "•" if d == t else ""
            cells.append(B(text=f"{mark}{d.day}", callback_data=f"w:d:{d.isoformat()}"))
            d += timedelta(days=1)
        cells += [B(text=" ", callback_data="w:x")] * (-len(cells) % 7)
        rows += _rows(cells, 7)
        return InlineKeyboardMarkup(inline_keyboard=rows + _nav(st))
    days = [B(text="Сегодня", callback_data=f"w:d:{t.isoformat()}"),
            B(text="Завтра", callback_data=f"w:d:{(t + timedelta(days=1)).isoformat()}")]
    more = []
    for i in range(2, 14):
        d = t + timedelta(days=i)
        more.append(B(text=f"{WD[d.weekday()]} {d.day}", callback_data=f"w:d:{d.isoformat()}"))
    rows = [days] + _rows(more, 4) + [[B(text="📅 Другая дата", callback_data=f"w:m:{t:%Y-%m}")]]
    return InlineKeyboardMarkup(inline_keyboard=rows + _nav(st))


def kb_time(st):
    d = date.fromisoformat(st["d"]["date"])
    pairs = sch.pairs_for(d)
    have = {p["n"] for p in pairs}
    bells = db.get("bells", db.DEFAULT_BELLS)
    busy = [(sch.to_min(p["start"]), sch.to_min(p["end"])) for p in pairs]
    # 1) пары этого дня — галочками прямо здесь
    rows = [[B(text=("✅ " if i in have else "") + f"{i} пара", callback_data=f"w:p:{i}")
             for i in range(1, len(bells) + 1)][:3],
            [B(text=("✅ " if i in have else "") + f"{i} пара", callback_data=f"w:p:{i}")
             for i in range(1, len(bells) + 1)][3:]]
    # 2) снимаю ровно на паре — время пары целиком
    # можно отметить несколько пар подряд — время станет от начала первой до конца последней
    tps = set(st.get("tps") or [])
    pb = [B(text=("✅ " if i in tps else "📷 ") + f"на {i} паре", callback_data=f"w:tp:{i}") for i in range(1, len(bells) + 1)]
    rows.append(pb[:3])
    if len(pb) > 3:
        rows.append(pb[3:])
    if tps:
        rows.append([B(text=f"➡️ Дальше · {st['d'].get('start')}–{st['d'].get('end')}", callback_data="w:tpd:1")])
    # 3) быстрые кнопки от пар
    quick = []
    for k, p in enumerate(pairs):
        nxt = pairs[k + 1] if k + 1 < len(pairs) else None
        if nxt is None:
            quick.append(B(text=f"После пар · {p['end']}", callback_data=f"w:t:{p['end']}"))
        elif sch.to_min(nxt["start"]) - sch.to_min(p["end"]) >= 30:
            quick.append(B(text=f"Между {p['n']} и {nxt['n']} · {p['end']}", callback_data=f"w:t:{p['end']}"))
    if pairs and sch.to_min(pairs[0]["start"]) >= 9 * 60 + 30:
        quick.insert(0, B(text=f"До пар · {sch.from_min(sch.to_min(pairs[0]['start']) - 120)}",
                          callback_data=f"w:t:{sch.from_min(sch.to_min(pairs[0]['start']) - 120)}"))
    rows += _rows(quick, 2)
    # 3) любые часы
    mm = 30 if st.get("half") else 0
    hours = []
    for h in range(8, 23):
        m = h * 60 + mm
        on_pair = any(x <= m < y for x, y in busy)
        hours.append(B(text=("🎓" if on_pair else "") + f"{h}:{mm:02d}", callback_data=f"w:t:{sch.from_min(m)}"))
    rows += _rows(hours, 5)
    rows.append([B(text="Ровно :00" if mm else "·  :00  ·", callback_data="w:half:0"),
                 B(text="·  :30  ·" if mm else "Пол-часа :30", callback_data="w:half:1")])
    rows.append([B(text="Весь день, без времени", callback_data="w:t:-")])
    return InlineKeyboardMarkup(inline_keyboard=rows + _nav(st))


def kb_dur(st):
    btns = [B(text=t, callback_data=f"w:u:{m}") for m, t in DURS]
    return InlineKeyboardMarkup(inline_keyboard=_rows(btns, 4) + _nav(st))


def kb_kind(st):
    cur = st["d"].get("kind")
    btns = [B(text=("✓ " if k == cur else "") + k, callback_data=f"w:k:{i}") for i, k in enumerate(kinds())]
    rows = _rows(btns, 3) + [[B(text="Пропустить", callback_data="w:k:-")]]
    return InlineKeyboardMarkup(inline_keyboard=rows + _nav(st))


def kb_gear(st):
    have = set(st["d"].get("gear") or [])
    park = gear_park()
    extra = [g for g in st["d"].get("gear") or [] if g not in park]  # своё, вписанное руками
    btns = [B(text=("✅ " if g in have else "") + g, callback_data=f"w:g:{i}") for i, g in enumerate(park + extra)]
    rows = _rows(btns, 3) + [[B(text="✍️ Своё", callback_data="w:f:gear"),
                              B(text="Готово ›", callback_data="w:gd")]]
    return InlineKeyboardMarkup(inline_keyboard=rows + _nav(st))


def kb_note(st):
    rows = [[B(text="Без комментария ›", callback_data="w:s:final")]]
    return InlineKeyboardMarkup(inline_keyboard=rows + _nav(st))


def _day_btn(d: date, act: str, label: str | None = None):
    return B(text=label or f"{WD[d.weekday()]} {d.day}", callback_data=f"w:{act}:{d.isoformat()}")


def kb_month(st, month: str, act: str, nav_act: str):
    y, mo = map(int, month.split("-"))
    first = date(y, mo, 1)
    nxt = date(y + (mo == 12), mo % 12 + 1, 1)
    prev = (first - timedelta(days=1)).replace(day=1)
    rows = [[B(text="‹", callback_data=f"w:{nav_act}:{prev:%Y-%m}"),
             B(text=f"{MONTHS[mo - 1]} {y}", callback_data="w:x"),
             B(text="›", callback_data=f"w:{nav_act}:{nxt:%Y-%m}")],
            [B(text=w, callback_data="w:x") for w in WD]]
    cells = [B(text=" ", callback_data="w:x")] * first.weekday()
    d = first
    while d < nxt:
        cells.append(_day_btn(d, act, f"{'•' if d == sch.today() else ''}{d.day}"))
        d += timedelta(days=1)
    cells += [B(text=" ", callback_data="w:x")] * (-len(cells) % 7)
    return rows + _rows(cells, 7)


def _base_day(st) -> date:
    d = st["d"].get("date")
    return max(date.fromisoformat(d), sch.today()) if d else sch.today()


def kb_deadline(st, month=None):
    if month:
        rows = kb_month(st, month, "dl", "dlm")
    else:
        base = _base_day(st)
        quick = [_day_btn(base + timedelta(days=n), "dl", f"+{n} дн · {(base + timedelta(days=n)).day}")
                 for n in (1, 2, 3, 5, 7, 10, 14, 21, 30)]
        rows = _rows(quick, 3) + [[B(text="📅 Другая дата", callback_data=f"w:dlm:{base:%Y-%m}")]]
    rows.append([B(text="Без дедлайна", callback_data="w:dl:-"), B(text="‹ Назад", callback_data="w:s:final")])
    return InlineKeyboardMarkup(inline_keyboard=rows)


def kb_edit_day(st, month=None):
    if month:
        rows = kb_month(st, month, "ed", "edm")
    else:
        base = _base_day(st)
        stop = date.fromisoformat(st["d"]["deadline"]) if st["d"].get("deadline") else base + timedelta(days=14)
        days = []
        d = base
        while d <= max(stop, base) and len(days) < 16:
            days.append(_day_btn(d, "ed", ("Сегодня" if d == sch.today() else None)))
            d += timedelta(days=1)
        rows = _rows(days, 4) + [[B(text="📅 Другая дата", callback_data=f"w:edm:{base:%Y-%m}")]]
    rows.append([B(text="Без монтажа", callback_data="w:ed:-"), B(text="‹ Назад", callback_data="w:s:final")])
    return InlineKeyboardMarkup(inline_keyboard=rows)


def kb_edit_time(st):
    d = date.fromisoformat(st["d"]["edit_date"])
    busy = [(sch.to_min(p["start"]), sch.to_min(p["end"])) for p in sch.pairs_for(d)]
    for s in db.list_shoots(d.isoformat(), d.isoformat()):
        if s.get("id") != st.get("edit_id") and sch.shoot_span(s):
            busy.append(sch.shoot_span(s))
    mm = 30 if st.get("half") else 0
    hours = []
    for h in range(8, 24):
        m = h * 60 + mm
        mark = "🎓" if any(x <= m < y for x, y in busy) else ""
        hours.append(B(text=f"{mark}{h}:{mm:02d}", callback_data=f"w:et:{sch.from_min(m)}"))
    rows = _rows(hours, 5)
    rows.append([B(text="Ровно :00" if mm else "·  :00  ·", callback_data="w:ehalf:0"),
                 B(text="·  :30  ·" if mm else "Пол-часа :30", callback_data="w:ehalf:1")])
    rows.append([B(text="Весь день, без времени", callback_data="w:et:-"), B(text="‹ Назад", callback_data="w:s:final")])
    return InlineKeyboardMarkup(inline_keyboard=rows)


EDURS = [(60, "1 ч"), (120, "2 ч"), (180, "3 ч"), (240, "4 ч"), (300, "5 ч"), (360, "6 ч"), (480, "8 ч"),
         (600, "10 ч")]


def kb_edit_dur(st):
    btns = [B(text=t, callback_data=f"w:eu:{m}") for m, t in EDURS]
    return InlineKeyboardMarkup(inline_keyboard=_rows(btns, 4) + [[B(text="‹ Назад", callback_data="w:s:final")]])


def groups() -> list[dict]:
    return db.get("groups", []) or []


def add_group(name: str):
    gs = groups()
    if name and not any(g["name"].lower() == name.lower() for g in gs):
        gs.append({"name": name[:40], "color": ""})
        db.put("groups", gs[:60])


def kb_grp(st):
    cur = st["d"].get("grp") or ""
    btns = [B(text=("✓ " if g["name"] == cur else "") + g["name"], callback_data=f"w:gp:{i}") for i, g in enumerate(groups())]
    rows = _rows(btns, 2) + [[B(text="✏️ Новая группа", callback_data="w:f:grp"),
                             B(text=("✓ " if not cur else "") + "Без группы", callback_data="w:gp:-")],
                            [B(text="‹ Назад", callback_data="w:s:final")]]
    return InlineKeyboardMarkup(inline_keyboard=rows)


def kb_final(st):
    rows = [
        [B(text="🗓 Дата", callback_data="w:s:date"), B(text="⏰ Время", callback_data="w:s:time"),
         B(text="⏳ Длительность", callback_data="w:s:dur")],
        [B(text="🎬 Тип", callback_data="w:s:kind"), B(text="🎒 Техника", callback_data="w:s:gear"),
         B(text="📝 Комментарий", callback_data="w:f:note")],
        [B(text="📍 Место", callback_data="w:f:place"), B(text="👤 Клиент", callback_data="w:f:client"),
         B(text="🏷 Название", callback_data="w:f:title")],
        [B(text=("✓ " if st["d"].get("venue") == "in" else "") + "🏠 Помещение",
           callback_data="w:v:" + ("-" if st["d"].get("venue") == "in" else "in")),
         B(text=("✓ " if st["d"].get("venue") == "out" else "") + "🌳 Улица",
           callback_data="w:v:" + ("-" if st["d"].get("venue") == "out" else "out"))],
        [B(text="🔴 Дедлайн", callback_data="w:s:deadline"), B(text="✂️ Монтаж", callback_data="w:s:eday"),
         B(text="🗂 Группа", callback_data="w:s:grp")],
        [B(text="✅ Сохранить", callback_data="w:save"), B(text="✖️ Отмена", callback_data="w:drop")],
    ]
    if st.get("edit_id"):
        rows[-1].insert(1, B(text="🗑 Удалить", callback_data=f"del:{st['edit_id']}"))
    return InlineKeyboardMarkup(inline_keyboard=rows)


PROMPTS = {
    "date": "Какой день?",
    "time": "Во сколько начало? Снимаешь на парах — отметь их «📷», можно несколько подряд.",
    "dur": "Сколько по времени?",
    "kind": "Что за съёмка?",
    "gear": "Что взять? Нажимай всё нужное, потом «Готово».",
    "note": "Напиши короткий комментарий одним сообщением — или пропусти.",
    "final": "Проверь и сохрани. Любое поле можно поменять кнопкой.",
    "deadline": "Когда сдать готовый материал?",
    "eday": "В какой день монтаж?",
    "etime": "Во сколько садишься монтировать? 🎓 — на паре или на съёмке.",
    "edur": "Сколько часов на монтаж?",
    "grp": "В какую группу? Группа — например, один заказчик: у его съёмок общий цвет в приложении.",
}
FIELD_ASK = {
    "note": "Напиши комментарий одним сообщением.",
    "place": "Напиши место (адрес, студия).",
    "client": "Напиши, с кем съёмка.",
    "title": "Напиши название съёмки.",
    "gear": "Напиши, что ещё взять (через запятую).",
    "grp": "Напиши название новой группы (например, имя заказчика).",
}
ORDER = ["date", "time", "dur", "kind", "gear", "note", "final"]


def view(st, month=None):
    step = st["step"]
    kb = {"date": lambda: kb_date(st, month), "time": lambda: kb_time(st), "dur": lambda: kb_dur(st),
          "kind": lambda: kb_kind(st), "gear": lambda: kb_gear(st), "note": lambda: kb_note(st),
          "final": lambda: kb_final(st), "deadline": lambda: kb_deadline(st, month),
          "eday": lambda: kb_edit_day(st, month), "etime": lambda: kb_edit_time(st),
          "edur": lambda: kb_edit_dur(st), "grp": lambda: kb_grp(st)}[step]()
    d = dict(st["d"])
    if step == "time" and d.get("date"):
        pairs = sch.pairs_for(date.fromisoformat(d["date"]))
        wd = ["понедельники", "вторники", "среды", "четверги", "пятницы", "субботы", "воскресенья"][date.fromisoformat(d["date"]).weekday()]
        extra = ("\n🎓 Пары: " + ", ".join(f"{p['n']}) {p['start']}–{p['end']}" for p in pairs) if pairs
                 else "\n🎓 Пар не отмечено") + (f"\n<i>Верхние кнопки — пары этого дня (запомню на все {wd}). "
                                                  f"«📷 на N паре» — снимаешь во время пары, время подставлю целиком. "
                                                  f"🎓 у часа = на паре.</i>")
    else:
        extra = ""
    head = card(d, False) if any(d.get(k) for k in ("date", "kind", "note", "gear", "deadline")) else "📷 <b>Новая съёмка</b>"
    return f"{head}\n\n<b>{PROMPTS[step]}</b>{extra}", kb


def next_step(st, after: str):
    if st["chain"]:
        i = ORDER.index(after) + 1
        st["step"] = ORDER[i]
        if st["step"] == "dur" and not st["d"].get("start"):
            st["step"] = "kind"
    else:
        st["step"] = "final"
    if st["step"] == "final":
        st["chain"] = False


async def show(bot: Bot, chat: int, st, edit_msg: Message | None = None, month=None):
    text, kb = view(st, month)
    if edit_msg is not None:
        try:
            await edit_msg.edit_text(text, parse_mode="HTML", reply_markup=kb)
            st["msg"] = edit_msg.message_id
            return
        except Exception:
            pass
    if st.get("msg"):  # у старого сообщения убираем кнопки, чтобы не путаться
        try:
            await bot.edit_message_reply_markup(chat_id=chat, message_id=st["msg"], reply_markup=None)
        except Exception:
            pass
    m = await bot.send_message(chat, text, parse_mode="HTML", reply_markup=kb)
    st["msg"] = m.message_id


def new_draft(note: str = "", source: str = "") -> dict:
    return {"d": {"note": note.strip()[:1500], "gear": [], "source": source[:4000]},
            "edit_id": None, "step": "date", "await": None, "half": False, "chain": True,
            "msg": None, "ts": time.time()}


@router.message(F.text == "➕ Съёмка")
@router.message(Command("new"))
async def cmd_new(m: Message):
    if not owner_ok(m):
        return
    old = pending.get(m.chat.id)
    st = pending[m.chat.id] = new_draft()
    st["msg"] = old.get("msg") if old else None  # show() уберёт кнопки у старого
    await show(m.bot, m.chat.id, st)


@router.callback_query(F.data.startswith("w:"))
async def cb_wizard(c: CallbackQuery):
    if not owner_ok(c):
        return
    chat = c.message.chat.id
    st = pending.get(chat)
    parts = c.data.split(":", 2)
    act, arg = parts[1], (parts[2] if len(parts) > 2 else "")
    if act == "x":
        return await c.answer()
    if not st or (st.get("msg") and c.message.message_id != st["msg"]):
        try:
            await c.message.edit_reply_markup(reply_markup=None)
        except Exception:
            pass
        return await c.answer("Это старое сообщение — работай с последним", show_alert=False)
    st["ts"] = time.time()
    d = st["d"]
    month = None

    if act == "drop":
        pending.pop(chat, None)
        await c.message.edit_text("Не сохранял.")
        return await c.answer()
    if act == "save":
        if not d.get("date"):
            st["step"] = "date"
            await show(c.bot, chat, st, c.message)
            return await c.answer("Сначала выбери дату")
        d["title"] = d.get("title") or make_title(d)
        data = {k: v for k, v in d.items() if k in db.FIELDS}
        s = db.update_shoot(st["edit_id"], data) if st.get("edit_id") else db.add_shoot(data)
        pending.pop(chat, None)
        await c.message.edit_text(card(s) + "\n\n✅ В календаре", parse_mode="HTML",
                                  reply_markup=InlineKeyboardMarkup(inline_keyboard=[[
                                      B(text="✏️ Изменить", callback_data=f"edit:{s['id']}"),
                                      B(text="🗑 Удалить", callback_data=f"del:{s['id']}")]]))
        return await c.answer("Сохранено")
    if act == "s":
        st["step"] = arg
    elif act == "m":
        month = arg
    elif act == "d":
        d["date"] = arg
        next_step(st, "date")
    elif act == "p":  # пара в этот день недели — вкл/выкл, запоминается
        wd = str(date.fromisoformat(d["date"]).isoweekday())
        week = db.get("week", db.DEFAULT_WEEK)
        cur = set(week.get(wd, [])) ^ {int(arg)}
        week[wd] = sorted(cur)
        db.put("week", week)
    elif act == "half":
        st["half"] = arg == "1"
    elif act == "t":
        if arg == "-":
            d["start"] = d["end"] = None
        else:
            old = (sch.to_min(d["end"]) - sch.to_min(d["start"])) if d.get("start") and d.get("end") else None
            d["start"] = arg
            if old and not st["chain"]:  # при переносе длительность сохраняется
                d["end"] = sch.from_min(min(sch.to_min(arg) + old, 23 * 60 + 59))
        next_step(st, "time")
    elif act == "tp":  # съёмка на парах: отмечаем одну или несколько, время — от первой до последней
        bells = db.get("bells", db.DEFAULT_BELLS)
        tps = set(st.get("tps") or []) ^ {int(arg)}
        st["tps"] = sorted(tps)
        if tps:
            d["start"] = bells[min(tps) - 1][0]
            d["end"] = bells[max(tps) - 1][1]
    elif act == "tpd":  # пары выбраны — дальше, длительность уже понятна
        st.pop("tps", None)
        next_step(st, "time")
        if st["step"] == "dur":
            next_step(st, "dur")
    elif act == "gp":  # группа съёмок
        gs = groups()
        d["grp"] = "" if arg == "-" or int(arg) >= len(gs) else gs[int(arg)]["name"]
        st["step"] = "final"
    elif act == "v":  # где снимаем: помещение / улица / не важно
        d["venue"] = "" if arg == "-" else arg
    elif act == "u":
        mins = int(arg)
        d["end"] = sch.from_min(min(sch.to_min(d["start"]) + mins, 23 * 60 + 59)) if mins and d.get("start") else None
        next_step(st, "dur")
    elif act == "k":
        ks = kinds()
        d["kind"] = "" if arg == "-" or int(arg) >= len(ks) else ks[int(arg)]
        next_step(st, "kind")
    elif act == "g":
        park = gear_park()
        allg = park + [x for x in d.get("gear") or [] if x not in park]
        g = allg[int(arg)]
        gear = d.setdefault("gear", [])
        gear.remove(g) if g in gear else gear.append(g)
    elif act == "gd":
        next_step(st, "gear")
        if st["step"] == "note" and d.get("note"):  # комментарий уже есть из присланного текста
            st["step"] = "final"
            st["chain"] = False
    elif act in ("dlm", "edm"):
        month = arg
    elif act == "dl":
        d["deadline"] = None if arg == "-" else arg
        st["step"] = "final"
    elif act == "ed":
        if arg == "-":
            d["edit_date"] = d["edit_start"] = d["edit_end"] = None
            st["step"] = "final"
        else:
            d["edit_date"] = arg
            st["step"] = "etime"
    elif act == "ehalf":
        st["half"] = arg == "1"
    elif act == "et":
        if arg == "-":
            d["edit_start"] = d["edit_end"] = None
            st["step"] = "final"
        else:
            d["edit_start"] = arg
            st["step"] = "edur"
    elif act == "eu":
        d["edit_end"] = sch.from_min(min(sch.to_min(d["edit_start"]) + int(arg), 23 * 60 + 59))
        st["step"] = "final"
    elif act == "f":
        st["await"] = arg
        await c.message.answer(FIELD_ASK[arg])
        return await c.answer()
    await show(c.bot, chat, st, c.message, month)
    await c.answer()


@router.callback_query(F.data.startswith("ck:"))
async def cb_check(c: CallbackQuery):
    _, sid, i = c.data.split(":")
    s = db.get_shoot(int(sid))
    if not s:
        await c.answer("Съёмки уже нет")
        return
    items = checklist(s)
    i = int(i)
    if i >= len(items):
        await c.answer("Список поменялся")
        await c.message.edit_text(checklist_text(s), parse_mode="HTML", reply_markup=kb_checklist(s))
        return
    done = list(s.get("checked") or [])
    x = items[i]
    done.remove(x) if x in done else done.append(x)
    s = db.update_shoot(s["id"], {"checked": done})
    await c.answer()
    await c.message.edit_text(checklist_text(s), parse_mode="HTML", reply_markup=kb_checklist(s))


@router.message(Command("prep"))
async def cmd_prep(m: Message):
    """Сборы на ближайшие съёмки (сегодня и завтра)."""
    t = sch.today()
    shoots = db.list_shoots(t.isoformat(), (t + timedelta(days=1)).isoformat())
    if not shoots:
        await m.answer("Сегодня и завтра съёмок нет — собирать нечего.")
    for s in shoots:
        await m.answer(checklist_text(s), parse_mode="HTML", reply_markup=kb_checklist(s))


@router.callback_query(F.data.startswith("del:"))
async def cb_del(c: CallbackQuery):
    if not owner_ok(c):
        return
    db.delete_shoot(int(c.data.split(":")[1]))
    pending.pop(c.message.chat.id, None)
    await c.message.edit_text("🗑 Удалено.")
    await c.answer()


@router.callback_query(F.data.startswith("edit:"))
async def cb_edit(c: CallbackQuery):
    if not owner_ok(c):
        return
    sid = int(c.data.split(":")[1])
    s = db.get_shoot(sid)
    if not s:
        return await c.answer("Съёмки уже нет")
    st = pending[c.message.chat.id] = {"d": {k: s.get(k) for k in db.FIELDS}, "edit_id": sid, "step": "final",
                                       "await": None, "half": False, "chain": False, "msg": None, "ts": time.time()}
    st["d"]["gear"] = list(s.get("gear") or [])
    await show(c.bot, c.message.chat.id, st, c.message)
    await c.answer()


# ---------- любой текст: ответ на поле мастера или комментарий к новой съёмке ----------

_buffers: dict[int, list[str]] = {}
_timers: dict[int, asyncio.Task] = {}


@router.message(F.text | F.caption)
async def on_text(m: Message):
    if not owner_ok(m):
        return await m.answer("Это личный бот.")
    chat = m.chat.id
    text = m.text or m.caption or ""
    st = pending.get(chat)
    if st and st.get("await") and m.forward_origin is None:
        field, st["await"] = st["await"], None
        if field == "gear":
            st["d"].setdefault("gear", [])
            st["d"]["gear"] += [g.strip() for g in text.replace(";", ",").split(",") if g.strip()]
        else:
            st["d"][field] = text.strip()[:1500]
        if field == "grp":
            st["d"]["grp"] = text.strip()[:40]
            add_group(st["d"]["grp"])
            st["step"] = "final"
        if field == "note" and st["chain"]:
            st["step"], st["chain"] = "final", False
        return await show(m.bot, chat, st)
    # пачку пересланных сообщений склеиваем в один комментарий (2 секунды тишины)
    who = None
    if m.forward_origin is not None:
        o = m.forward_origin
        who = getattr(getattr(o, "sender_user", None), "first_name", None) or getattr(o, "sender_user_name", None) \
            or getattr(getattr(o, "chat", None), "title", None)
    _buffers.setdefault(chat, []).append(f"{who}: {text}" if who else text)
    if chat in _timers:
        _timers[chat].cancel()
    _timers[chat] = asyncio.create_task(_flush(m.bot, chat))


async def _flush(bot: Bot, chat: int):
    try:
        await asyncio.sleep(2.0)
    except asyncio.CancelledError:
        return
    items = _buffers.pop(chat, [])
    _timers.pop(chat, None)
    if not items:
        return
    text = "\n".join(items)
    st = pending.get(chat)
    if st and time.time() - st["ts"] < 1800 and not st["d"].get("note"):
        st["d"]["note"] = text[:1500]  # незаконченная съёмка без комментария — дописываем в неё
        st["ts"] = time.time()
    else:
        old = st
        st = pending[chat] = new_draft(text, text)
        st["msg"] = old.get("msg") if old else None
    await show(bot, chat, st)
# ---------- напоминания и сводки ----------

async def reminders(bot: Bot):
    sent_digest = set()
    while True:
        try:
            owner = db.get("owner_id")
            if owner:
                n = sch.now()
                # за 2 часа до съёмки
                for s in db.list_shoots(n.date().isoformat(), (n.date() + timedelta(days=1)).isoformat()):
                    if s.get("reminded") or not s.get("start"):
                        continue
                    start = n.replace(hour=0, minute=0, second=0, microsecond=0) \
                        + timedelta(days=(date.fromisoformat(s["date"]) - n.date()).days, minutes=sch.to_min(s["start"]))
                    if timedelta(0) <= start - n <= timedelta(hours=2):
                        await bot.send_message(owner, "⏰ Скоро съёмка\n\n" + card(s), parse_mode="HTML")
                        db.mark_reminded(s["id"])
                # подпись приложения на айфоне: за сутки и за 3 часа до конца
                until = db.get("resign_until")
                if until:
                    from datetime import datetime
                    exp = datetime.fromisoformat(until).astimezone(sch.TZ)
                    left = exp - n
                    warned = db.get("resign_warned", [])
                    for tag, lim in (("day", timedelta(hours=24)), ("3h", timedelta(hours=3))):
                        if tag not in warned and timedelta(0) < left <= lim:
                            await bot.send_message(
                                owner,
                                f"📲 Приложение «Съёмки» перестанет открываться {sch.human_date(exp.date())} "
                                f"в {exp:%H:%M}. Подключи айфон проводом к компьютеру и напиши Claude «переустанови Съёмки» — "
                                f"данные и виджеты сохранятся.")
                            warned.append(tag)
                            db.put("resign_warned", warned)
                            break
                # накануне в 19:00 — сборы на каждую завтрашнюю съёмку с галочками
                if n.hour >= 19:
                    tm = (n.date() + timedelta(days=1)).isoformat()
                    sent = db.get("prep_sent", [])
                    for s in db.list_shoots(tm, tm):
                        key_p = f"{s['id']}:{tm}"
                        if key_p not in sent and checklist(s):
                            await bot.send_message(owner, checklist_text(s), parse_mode="HTML",
                                                   reply_markup=kb_checklist(s))
                            sent = (sent + [key_p])[-200:]
                            db.put("prep_sent", sent)
                # вечером — что завтра
                key = ("eve", n.date())
                if n.hour == 21 and key not in sent_digest:
                    tm = n.date() + timedelta(days=1)
                    if db.list_shoots(tm.isoformat(), tm.isoformat()) or db.edits_on(tm.isoformat()) \
                            or db.deadlines_on(tm.isoformat()):
                        await bot.send_message(owner, "🌙 Завтра\n\n" + day_text(tm), parse_mode="HTML")
                    sent_digest.add(key)
        except Exception as e:  # сторож не должен падать
            print("reminders:", e)
        await asyncio.sleep(60)


async def run_bot(token: str):
    bot = Bot(token)
    dp = Dispatcher()
    dp.include_router(router)
    await bot.set_my_commands([
        BotCommand(command="new", description="Новая съёмка"),
        BotCommand(command="day", description="Сегодня"),
        BotCommand(command="tomorrow", description="Завтра"),
        BotCommand(command="week", description="Неделя"),
        BotCommand(command="free", description="Свободные окна"),
        BotCommand(command="prep", description="Сборы на съёмку"),
        BotCommand(command="pairs", description="Расписание пар"),
        BotCommand(command="link", description="Подписка и ключ для приложения"),
    ])
    asyncio.create_task(reminders(bot))
    await dp.start_polling(bot, handle_signals=False)
