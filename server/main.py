"""Сервер: бот + маленький сайт для приложения и подписки Календаря.

Запуск: uvicorn main:app --host 127.0.0.1 --port 8090
Переменные: BOT_TOKEN, ANTHROPIC_API_KEY, PUBLIC_URL, SHOOTS_DB (необязательно).
"""
import asyncio
import logging
import os
import secrets
from contextlib import asynccontextmanager
from datetime import date, timedelta

from fastapi import Depends, FastAPI, Header, HTTPException, Query
from fastapi.responses import HTMLResponse, Response
from pydantic import BaseModel

import bot
import db
import weather
import ics
import schedule as sch


logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")


async def _bot_forever(token: str):
    # бот не должен молча умирать: падение — в журнал и перезапуск через 5 с
    while True:
        try:
            await bot.run_bot(token)
        except asyncio.CancelledError:
            raise
        except Exception:
            logging.exception("бот упал, перезапуск")
        await asyncio.sleep(5)


@asynccontextmanager
async def lifespan(app: FastAPI):
    db.init()
    task = None
    if os.environ.get("BOT_TOKEN"):
        task = asyncio.create_task(_bot_forever(os.environ["BOT_TOKEN"]))
    yield
    if task:
        task.cancel()


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None)


def auth(authorization: str = Header(default="")):
    tok = authorization.removeprefix("Bearer ").strip()
    if not tok or not secrets.compare_digest(tok, db.get("api_token", "")):
        raise HTTPException(401, "нет доступа")


class ShootIn(BaseModel):
    date: str
    start: str | None = None
    end: str | None = None
    title: str
    kind: str = ""
    place: str = ""
    client: str = ""
    gear: list[str] = []
    note: str = ""
    color: str = ""
    deadline: str | None = None
    edit_date: str | None = None
    edit_start: str | None = None
    edit_end: str | None = None
    venue: str = ""
    grp: str = ""
    checked: list[str] = []


class ShootPatch(BaseModel):
    date: str | None = None
    start: str | None = None
    end: str | None = None
    title: str | None = None
    kind: str | None = None
    place: str | None = None
    client: str | None = None
    gear: list[str] | None = None
    note: str | None = None
    color: str | None = None
    deadline: str | None = None
    edit_date: str | None = None
    edit_start: str | None = None
    edit_end: str | None = None
    venue: str | None = None
    grp: str | None = None
    checked: list[str] | None = None


class GearPark(BaseModel):
    items: list[str]


class Schedule(BaseModel):
    bells: list[list[str]]
    week: dict[str, list[int]]


@app.get("/health")
def health():
    return {"ok": True}


@app.get("/api/calendar", dependencies=[Depends(auth)])
def calendar(start: str = Query(alias="from"), end: str = Query(alias="to")):
    """Съёмки и пары за период — всё, что нужно приложению для экрана."""
    a, b = date.fromisoformat(start), date.fromisoformat(end)
    if (b - a).days > 400:
        raise HTTPException(400, "слишком длинный период")
    days = {d.isoformat(): sch.pairs_for(d) for d in sch.date_range(a, b)}
    shoots = db.list_touching(start, end)
    return {"shoots": shoots, "pairs": days,
            "bells": db.get("bells"), "week": db.get("week"), "gear_park": db.get("gear_park", db.DEFAULT_GEAR),
            "kinds": db.get("kinds", db.DEFAULT_KINDS), "weather": weather.for_shoots(shoots),
            "groups": db.get("groups", []), "prep": db.get("prep", db.DEFAULT_PREP),
            "prep_for": db.get("prep_for", {})}


class Group(BaseModel):
    name: str
    color: str = ""


class Groups(BaseModel):
    items: list[Group]


@app.put("/api/groups", dependencies=[Depends(auth)])
def put_groups(g: Groups):
    """Группы съёмок (заказчики) и их цвета — общий список бота и приложения."""
    seen, items = set(), []
    for x in g.items:
        n = x.name.strip()[:40]
        if n and n.lower() not in seen:
            seen.add(n.lower())
            items.append({"name": n, "color": x.color.strip()[:9]})
    db.put("groups", items[:60])
    return {"items": items}


@app.get("/api/weather", dependencies=[Depends(auth)])
def get_weather(day: str, start: str | None = None, place: str = ""):
    """Прогноз для редактора: ещё не сохранённая уличная съёмка."""
    return {"weather": weather.forecast(day, start or None, place)}


@app.get("/api/kinds", dependencies=[Depends(auth)])
def get_kinds():
    return {"items": db.get("kinds", db.DEFAULT_KINDS)}


@app.put("/api/kinds", dependencies=[Depends(auth)])
def put_kinds(g: GearPark):
    seen, items = set(), []
    for x in g.items:
        x = x.strip()[:30]
        if x and x.lower() not in seen:
            seen.add(x.lower())
            items.append(x)
    db.put("kinds", items[:40] or db.DEFAULT_KINDS)
    return {"items": db.get("kinds")}


@app.post("/api/shoots", dependencies=[Depends(auth)])
def create(s: ShootIn):
    return db.add_shoot(s.model_dump())


@app.patch("/api/shoots/{sid}", dependencies=[Depends(auth)])
def patch(sid: int, s: ShootPatch):
    data = s.model_dump(exclude_unset=True)
    r = db.update_shoot(sid, data)
    if not r:
        raise HTTPException(404, "нет такой съёмки")
    return r


@app.delete("/api/shoots/{sid}", dependencies=[Depends(auth)])
def remove(sid: int):
    if not db.delete_shoot(sid):
        raise HTTPException(404, "нет такой съёмки")
    return {"ok": True}


@app.get("/api/gear", dependencies=[Depends(auth)])
def get_gear():
    return {"items": db.get("gear_park", db.DEFAULT_GEAR)}


@app.put("/api/gear", dependencies=[Depends(auth)])
def put_gear(g: GearPark):
    seen, items = set(), []
    for x in g.items:
        x = x.strip()[:40]
        if x and x.lower() not in seen:
            seen.add(x.lower())
            items.append(x)
    db.put("gear_park", items[:60])
    return {"items": db.get("gear_park")}


class Prep(BaseModel):
    items: list[str]
    links: dict[str, list[str]] | None = None   # пункт → нужен, если берёшь что-то из этого



@app.put("/api/prep", dependencies=[Depends(auth)])
def put_prep(g: Prep):
    seen, items = set(), []
    for x in g.items:
        x = x.strip()[:60]
        if x and x.lower() not in seen:
            seen.add(x.lower())
            items.append(x)
    items = items[:40]
    db.put("prep", items)
    if g.links is not None:
        db.put("prep_for", {k: [t.strip()[:40] for t in v if t.strip()][:30]
                            for k, v in g.links.items() if k in items and v})
    return {"items": db.get("prep"), "links": db.get("prep_for", {})}


class Resign(BaseModel):
    expires: str            # ISO-время, до которого действует подпись приложения на айфоне


@app.put("/api/resign", dependencies=[Depends(auth)])
def put_resign(r: Resign):
    """Приложение сообщает, когда истекает его подпись — бот напомнит переустановить за день."""
    if db.get("resign_until") != r.expires:
        db.put("resign_until", r.expires)
        db.put("resign_warned", [])
    return {"ok": True}


@app.get("/api/schedule", dependencies=[Depends(auth)])
def get_schedule():
    return {"bells": db.get("bells"), "week": db.get("week")}


@app.put("/api/schedule", dependencies=[Depends(auth)])
def put_schedule(s: Schedule):
    db.put("bells", s.bells)
    db.put("week", {str(k): sorted(set(v)) for k, v in s.week.items()})
    return {"bells": db.get("bells"), "week": db.get("week")}


@app.get("/connect/{token}")
def connect_page(token: str):
    """Телеграм не открывает ссылки semki:// — даём обычную, она перекидывает в приложение."""
    if not secrets.compare_digest(token, db.get("api_token", "")):
        raise HTTPException(404)
    from urllib.parse import quote
    base = os.environ.get("PUBLIC_URL", "").rstrip("/")
    link = f"semki://connect?server={quote(base, safe='')}&key={quote(token, safe='')}"
    html = f"""<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>Съёмки</title><style>body{{font:17px -apple-system,sans-serif;background:#111;color:#eee;display:flex;
flex-direction:column;align-items:center;justify-content:center;height:90vh;gap:18px;text-align:center}}
a{{background:#3ddc97;color:#000;padding:16px 28px;border-radius:30px;text-decoration:none;font-weight:600}}</style>
<p>Подключаю приложение «Съёмки»…</p><a href="{link}">Открыть «Съёмки»</a>
<script>location.href={link!r};</script>"""
    return HTMLResponse(html)


@app.get("/cal/{token}.ics")
def subscription(token: str, pairs: int = 1):
    if not secrets.compare_digest(token, db.get("api_token", "")):
        raise HTTPException(404)
    return Response(ics.build(with_pairs=bool(pairs)), media_type="text/calendar; charset=utf-8")
