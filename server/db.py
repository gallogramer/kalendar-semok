"""База съёмок: один файл SQLite рядом с ботом."""
import json
import os
import secrets
import sqlite3
from contextlib import contextmanager
from pathlib import Path

DB_PATH = Path(os.environ.get("SHOOTS_DB", Path(__file__).with_name("shoots.sqlite3")))

# Звонки пар (Слава, 10.12.2026)
DEFAULT_BELLS = [
    ["10:00", "11:30"],
    ["11:40", "13:10"],
    ["13:40", "15:10"],
    ["15:20", "16:50"],
    ["17:00", "18:30"],
]
# По каким дням какие пары: ключ — день недели 1..7 (пн..вс), значение — номера пар.
# Парк техники по умолчанию — Слава правит его в настройках приложения
# типы съёмок — общий список бота и приложения, Слава правит его в настройках
DEFAULT_KINDS = ["Портрет", "Репортаж", "Свадьба", "Love story", "Семейная", "Предметка",
                 "Клип", "Интервью", "Контент", "Мероприятие", "Бэкстейдж", "Другое"]
DEFAULT_GEAR = ["Вторая камера", "24–70", "35 мм", "50 мм", "85 мм", "70–200", "Свет", "Стаб",
                "Штатив", "Петлички", "Рекордер", "Дрон", "Отражатель", "Фон"]
# что проверить накануне каждой съёмки — Слава правит в настройках («Подготовка»)
DEFAULT_PREP = ["Освободить карты памяти", "Зарядить аккумуляторы камеры", "Проверить настройки камеры",
                "Протереть объективы", "Зарядить свет", "Зарядить петлички и рекордер", "Зарядить стаб",
                "Зарядить вторую камеру", "Зарядить дрон, проверить пропеллеры", "Почистить отражатель",
                "Посмотреть дорогу и погоду", "Зарядить телефон и пауэрбанк"]
# пункт появляется в сборах, только если берёшь что-то из этой техники (по названию без количества);
# пункта нет в словаре — нужен всегда
DEFAULT_PREP_FOR = {
    "Протереть объективы": ["24–70", "35 мм", "50 мм", "85 мм", "70–200"],
    "Зарядить свет": ["Свет", "Софтбокс"],
    "Зарядить петлички и рекордер": ["Петлички", "Рекордер"],
    "Зарядить стаб": ["Стаб"],
    "Зарядить вторую камеру": ["Вторая камера"],
    "Зарядить дрон, проверить пропеллеры": ["Дрон"],
    "Почистить отражатель": ["Отражатель"],
}
OLD_PREP = ["Зарядить аккумуляторы", "Освободить карты памяти", "Зарядить свет", "Протереть объективы",
            "Проверить настройки камеры", "Зарядить телефон и пауэрбанк", "Посмотреть дорогу и погоду"]
DEFAULT_WEEK = {"1": [], "2": [], "3": [], "4": [], "5": [], "6": [], "7": []}

SCHEMA = """
CREATE TABLE IF NOT EXISTS shoots (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL,            -- 2026-12-14
    start TEXT,                    -- 14:00 или NULL (весь день / время не известно)
    end TEXT,                      -- 16:00 или NULL
    title TEXT NOT NULL,
    kind TEXT DEFAULT '',          -- тип съёмки
    place TEXT DEFAULT '',
    client TEXT DEFAULT '',
    gear TEXT DEFAULT '[]',        -- JSON-список техники
    note TEXT DEFAULT '',
    source TEXT DEFAULT '',        -- исходное сообщение
    color TEXT DEFAULT '',
    deadline TEXT,                 -- 2026-12-20: когда сдать материал
    edit_date TEXT,                -- день монтажа
    edit_start TEXT,               -- 11:00
    edit_end TEXT,                 -- 15:00
    venue TEXT DEFAULT '',         -- '' не указано, 'in' помещение, 'out' улица
    grp TEXT DEFAULT '',           -- группа съёмок (например, один заказчик)
    checked TEXT DEFAULT '[]',     -- JSON: пункты сборов, отмеченные галочкой
    reminded INTEGER DEFAULT 0,
    created TEXT DEFAULT (datetime('now')),
    updated TEXT DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS shoots_date ON shoots(date);
CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""

FIELDS = ["date", "start", "end", "title", "kind", "place", "client", "gear", "note", "source", "color",
          "deadline", "edit_date", "edit_start", "edit_end", "venue", "grp", "checked"]
NULLABLE = ("start", "end", "deadline", "edit_date", "edit_start", "edit_end")
# поля, добавленные после первого запуска: старой базе докидываем столбцы
LATE_COLUMNS = ["deadline", "edit_date", "edit_start", "edit_end", "venue", "grp", "checked"]
JSON_LISTS = ("gear", "checked")


@contextmanager
def conn():
    c = sqlite3.connect(DB_PATH)
    c.row_factory = sqlite3.Row
    try:
        yield c
        c.commit()
    finally:
        c.close()


def init():
    with conn() as c:
        c.executescript(SCHEMA)
        have = {r["name"] for r in c.execute("PRAGMA table_info(shoots)")}
        for col in LATE_COLUMNS:
            if col not in have:
                c.execute(f"ALTER TABLE shoots ADD COLUMN {col} TEXT" + (" DEFAULT ''" if col in ("venue", "grp") else " DEFAULT '[]'" if col == "checked" else ""))
    if get("api_token") is None:
        put("api_token", secrets.token_urlsafe(24))
    if get("bells") is None:
        put("bells", DEFAULT_BELLS)
    if get("week") is None:
        put("week", DEFAULT_WEEK)
    if get("gear_park") is None:
        put("gear_park", DEFAULT_GEAR)
    if get("kinds") is None:
        put("kinds", DEFAULT_KINDS)
    if get("prep") is None or get("prep") == OLD_PREP:   # первый список без привязок — заменить
        put("prep", DEFAULT_PREP)
        put("prep_for", DEFAULT_PREP_FOR)
    if get("prep_for") is None:
        put("prep_for", {})


def get(key, default=None):
    with conn() as c:
        r = c.execute("SELECT value FROM settings WHERE key=?", (key,)).fetchone()
    return json.loads(r["value"]) if r else default


def put(key, value):
    with conn() as c:
        c.execute(
            "INSERT INTO settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
            (key, json.dumps(value, ensure_ascii=False)),
        )


def _row(r):
    d = dict(r)
    for k in JSON_LISTS:
        try:
            d[k] = json.loads(d.get(k) or "[]")
        except ValueError:
            d[k] = []
    return d


def _clean(data):
    out = {}
    for k in FIELDS:
        if k in data:
            v = data[k]
            if k in JSON_LISTS:
                v = json.dumps(v if isinstance(v, list) else [x.strip() for x in str(v or "").split(",") if x.strip()],
                               ensure_ascii=False)
            elif v == "" and k in NULLABLE:
                v = None
            elif v is None and k not in NULLABLE:
                v = ""
            out[k] = v
    return out


def add_shoot(data) -> dict:
    d = _clean(data)
    cols = ",".join(d)
    with conn() as c:
        cur = c.execute(f"INSERT INTO shoots({cols}) VALUES({','.join('?' * len(d))})", list(d.values()))
        sid = cur.lastrowid
    return get_shoot(sid)


def update_shoot(sid, data) -> dict | None:
    d = _clean(data)
    if not d:
        return get_shoot(sid)
    sets = ",".join(f"{k}=?" for k in d) + ",updated=datetime('now')" + ("" if set(d) == {"checked"} else ",reminded=0")
    with conn() as c:
        c.execute(f"UPDATE shoots SET {sets} WHERE id=?", [*d.values(), sid])
    return get_shoot(sid)


def delete_shoot(sid) -> bool:
    with conn() as c:
        return c.execute("DELETE FROM shoots WHERE id=?", (sid,)).rowcount > 0


def get_shoot(sid) -> dict | None:
    with conn() as c:
        r = c.execute("SELECT * FROM shoots WHERE id=?", (sid,)).fetchone()
    return _row(r) if r else None


def list_shoots(date_from: str, date_to: str) -> list[dict]:
    with conn() as c:
        rows = c.execute(
            "SELECT * FROM shoots WHERE date BETWEEN ? AND ? ORDER BY date, COALESCE(start,'00:00')",
            (date_from, date_to),
        ).fetchall()
    return [_row(r) for r in rows]


def list_touching(date_from: str, date_to: str) -> list[dict]:
    """Съёмки, у которых в периоде есть сама съёмка, монтаж или дедлайн."""
    with conn() as c:
        rows = c.execute(
            "SELECT * FROM shoots WHERE date BETWEEN ?1 AND ?2 OR deadline BETWEEN ?1 AND ?2 "
            "OR edit_date BETWEEN ?1 AND ?2 ORDER BY date, COALESCE(start,'00:00')",
            (date_from, date_to),
        ).fetchall()
    return [_row(r) for r in rows]


def edits_on(day: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM shoots WHERE edit_date=? ORDER BY COALESCE(edit_start,'00:00')",
                         (day,)).fetchall()
    return [_row(r) for r in rows]


def deadlines_on(day: str) -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM shoots WHERE deadline=?", (day,)).fetchall()
    return [_row(r) for r in rows]


def all_shoots() -> list[dict]:
    with conn() as c:
        rows = c.execute("SELECT * FROM shoots ORDER BY date, COALESCE(start,'00:00')").fetchall()
    return [_row(r) for r in rows]


def mark_reminded(sid):
    with conn() as c:
        c.execute("UPDATE shoots SET reminded=1 WHERE id=?", (sid,))
