"""Телеграм-бот: пишешь или пересылаешь сообщение — съёмка попадает в календарь."""
import asyncio
import os
from datetime import date, timedelta

from aiogram import Bot, Dispatcher, F, Router
from aiogram.filters import Command, CommandStart
from aiogram.types import (BotCommand, CallbackQuery, InlineKeyboardButton, InlineKeyboardMarkup,
                           Message)

import db
import parser as ai
import schedule as sch

router = Router()
PUBLIC_URL = os.environ.get("PUBLIC_URL", "").rstrip("/")

# Черновики, ждущие «сохранить» / правки: chat_id -> {"draft": dict, "edit_id": int|None, "await_fix": bool}
pending: dict[int, dict] = {}


def owner_ok(m: Message | CallbackQuery) -> bool:
    owner = db.get("owner_id")
    uid = m.from_user.id
    if owner is None:
        db.put("owner_id", uid)
        return True
    return owner == uid


def card(s: dict, with_id=True) -> str:
    d = date.fromisoformat(s["date"])
    when = sch.human_date(d)
    if s.get("start"):
        when += f", {s['start']}" + (f"–{s['end']}" if s.get("end") else "")
    lines = [f"📷 <b>{s['title']}</b>" + (f"  <i>#{s['id']}</i>" if with_id and s.get("id") else ""), f"🗓 {when}"]
    if s.get("kind"):
        lines.append(f"🎬 {s['kind']}")
    if s.get("place"):
        lines.append(f"📍 {s['place']}")
    if s.get("client"):
        lines.append(f"👤 {s['client']}")
    if s.get("gear"):
        lines.append("🎒 " + ", ".join(s["gear"]))
    if s.get("note"):
        lines.append(f"📝 {s['note']}")
    cf = sch.conflicts(s)
    if cf:
        lines.append("⚠️ Попадает на " + ", ".join(f"{p['n']} пару ({p['start']}–{p['end']})" for p in cf))
    return "\n".join(lines)


def draft_kb() -> InlineKeyboardMarkup:
    return InlineKeyboardMarkup(inline_keyboard=[[
        InlineKeyboardButton(text="✅ Сохранить", callback_data="save"),
        InlineKeyboardButton(text="✏️ Поправить", callback_data="fix"),
        InlineKeyboardButton(text="✖️", callback_data="drop"),
    ]])


def saved_kb(sid: int) -> InlineKeyboardMarkup:
    return InlineKeyboardMarkup(inline_keyboard=[[
        InlineKeyboardButton(text="✏️ Изменить", callback_data=f"edit:{sid}"),
        InlineKeyboardButton(text="🗑 Удалить", callback_data=f"del:{sid}"),
    ]])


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
    items.sort()
    out += [x for _, x in items] or ["  свободно"]
    return "\n".join(out)


# ---------- команды ----------

@router.message(CommandStart())
async def start(m: Message):
    if not owner_ok(m):
        return await m.answer("Это личный бот.")
    await m.answer(
        "Привет! Я веду твой календарь съёмок.\n\n"
        "• Напиши как есть: «в субботу в 14 портрет на Патриках, взять 85 и свет»\n"
        "• Или перешли сюда сообщение клиента — сам вытащу дату, время, место и технику\n"
        "• Можно переслать несколько сообщений подряд и потом написать уточнение\n\n"
        "/day — сегодня, /tomorrow — завтра, /week — неделя\n"
        "/free — свободные окна на неделю\n"
        "/pairs — расписание пар\n"
        "/link — подписка для Календаря айфона и ключ для приложения",
        parse_mode="HTML")


@router.message(Command("day", "today"))
async def cmd_day(m: Message):
    if owner_ok(m):
        await m.answer(day_text(sch.today()), parse_mode="HTML")


@router.message(Command("tomorrow"))
async def cmd_tomorrow(m: Message):
    if owner_ok(m):
        await m.answer(day_text(sch.today() + timedelta(days=1)), parse_mode="HTML")


@router.message(Command("week"))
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


@router.message(Command("pairs"))
async def cmd_pairs(m: Message):
    if not owner_ok(m):
        return
    arg = (m.text or "").split(maxsplit=1)
    if len(arg) > 1:
        upd = sch.parse_pairs_command(arg[1])
        if not upd:
            return await m.answer("Не понял. Пример: /pairs пн 1-3, вт 2 4, ср нет")
        week = db.get("week", db.DEFAULT_WEEK)
        week.update(upd)
        db.put("week", week)
    bells = db.get("bells", db.DEFAULT_BELLS)
    b = "\n".join(f"{i}) {s}–{e}" for i, (s, e) in enumerate(bells, 1))
    await m.answer(f"<b>Звонки</b>\n{b}\n\n<b>По дням</b>\n{sch.week_text()}\n\n"
                   "Поменять: <code>/pairs пн 1-3, вт 2 4, ср нет</code>", parse_mode="HTML")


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
        f"<b>Для приложения</b> — сервер <code>{PUBLIC_URL}</code>, ключ <code>{tok}</code>",
        parse_mode="HTML")


# ---------- кнопки ----------

@router.callback_query(F.data == "save")
async def cb_save(c: CallbackQuery):
    if not owner_ok(c):
        return
    st = pending.pop(c.message.chat.id, None)
    if not st:
        return await c.answer("Черновик уже не актуален")
    drafts = st["drafts"]
    saved = []
    for d in drafts:
        if st.get("edit_id"):
            s = db.update_shoot(st["edit_id"], d)
        else:
            s = db.add_shoot(d)
        saved.append(s)
    await c.message.edit_text("\n\n".join(card(s) for s in saved) + "\n\n✅ В календаре", parse_mode="HTML",
                              reply_markup=saved_kb(saved[0]["id"]) if len(saved) == 1 else None)
    await c.answer("Сохранено")


@router.callback_query(F.data == "fix")
async def cb_fix(c: CallbackQuery):
    st = pending.get(c.message.chat.id)
    if not st or not owner_ok(c):
        return await c.answer("Черновик уже не актуален")
    st["await_fix"] = True
    await c.message.answer("Напиши, что поправить: «не в 14, а в 16», «место — Хлебозавод», «добавь стаб»")
    await c.answer()


@router.callback_query(F.data == "drop")
async def cb_drop(c: CallbackQuery):
    pending.pop(c.message.chat.id, None)
    await c.message.edit_text("Не сохранял.")
    await c.answer()


@router.callback_query(F.data.startswith("del:"))
async def cb_del(c: CallbackQuery):
    if not owner_ok(c):
        return
    sid = int(c.data.split(":")[1])
    db.delete_shoot(sid)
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
    pending[c.message.chat.id] = {"drafts": [s], "edit_id": sid, "await_fix": True}
    await c.message.answer("Что поменять в этой съёмке?")
    await c.answer()


# ---------- любые сообщения ----------

def _text_of(m: Message) -> str:
    t = m.text or m.caption or ""
    who = ""
    if m.forward_origin is not None:
        o = m.forward_origin
        name = getattr(getattr(o, "sender_user", None), "full_name", None) or getattr(o, "sender_user_name", None) \
            or getattr(getattr(o, "chat", None), "title", None) or "кто-то"
        when = getattr(o, "date", None)
        who = f"[Пересланное сообщение от {name}" + (f", написано {when:%d.%m.%Y %H:%M}" if when else "") + "] "
    return who + t


# склейка пачки пересланных сообщений: ждём 2 секунды тишины
_buffers: dict[int, list[str]] = {}
_timers: dict[int, asyncio.Task] = {}


@router.message(F.text | F.caption)
async def on_text(m: Message):
    if not owner_ok(m):
        return await m.answer("Это личный бот.")
    chat = m.chat.id
    st = pending.get(chat)
    if st and st.get("await_fix"):
        st["await_fix"] = False
        await m.bot.send_chat_action(chat, "typing")
        prev = {k: v for k, v in st["drafts"][0].items() if k in db.FIELDS}
        res = await ai.parse(m.text or "", previous=prev)
        if not res or not res.shoots:
            st["await_fix"] = True
            return await m.answer("Не понял правку, напиши ещё раз по-другому.")
        st["drafts"] = [x.model_dump() for x in res.shoots[:1]]
        return await m.answer(card(st["drafts"][0], False) + "\n\nТак?", parse_mode="HTML", reply_markup=draft_kb())

    _buffers.setdefault(chat, []).append(_text_of(m))
    if chat in _timers:
        _timers[chat].cancel()
    _timers[chat] = asyncio.create_task(_flush(m.bot, chat))


async def _flush(bot: Bot, chat: int):
    try:
        await asyncio.sleep(2.0)
    except asyncio.CancelledError:
        return
    texts = _buffers.pop(chat, [])
    _timers.pop(chat, None)
    if not texts:
        return
    await bot.send_chat_action(chat, "typing")
    res = await ai.parse("\n\n".join(texts))
    if res is None:
        return await bot.send_message(chat, "Не получилось разобрать — модель не ответила. Попробуй ещё раз.")
    if not res.shoots:
        return await bot.send_message(chat, res.question or "Не вижу тут съёмки. Напиши дату и что снимаем.")
    drafts = [x.model_dump() for x in res.shoots]
    for d in drafts:
        d["source"] = "\n\n".join(texts)[:4000]
    pending[chat] = {"drafts": drafts, "edit_id": None, "await_fix": False}
    head = "Нашёл съёмку:" if len(drafts) == 1 else f"Нашёл съёмок: {len(drafts)}"
    tail = f"\n\n❓ {res.question}" if res.question else ""
    await bot.send_message(chat, head + "\n\n" + "\n\n".join(card(d, False) for d in drafts) + tail,
                           parse_mode="HTML", reply_markup=draft_kb())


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
                # вечером — что завтра
                key = ("eve", n.date())
                if n.hour == 21 and key not in sent_digest:
                    tm = n.date() + timedelta(days=1)
                    if db.list_shoots(tm.isoformat(), tm.isoformat()):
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
        BotCommand(command="day", description="Сегодня"),
        BotCommand(command="tomorrow", description="Завтра"),
        BotCommand(command="week", description="Неделя"),
        BotCommand(command="free", description="Свободные окна"),
        BotCommand(command="pairs", description="Расписание пар"),
        BotCommand(command="link", description="Подписка и ключ для приложения"),
    ])
    asyncio.create_task(reminders(bot))
    await dp.start_polling(bot, handle_signals=False)
