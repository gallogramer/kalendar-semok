"""Мини-прогноз погоды на момент уличной съёмки.

Координаты места ищем один раз (Nominatim, «<место>, Москва») и запоминаем;
не нашли — берём центр Москвы. Прогноз — Open-Meteo по часам, кэш на час.
Всё работает с сервера: телефону на мобильном интернете за границу ходить не нужно.
"""
import json
import time
import urllib.parse
import urllib.request
from datetime import date, datetime

import db

MOSCOW = (55.7558, 37.6173)
UA = {"User-Agent": "semki-calendar/1.0"}
_cache: dict = {}  # (lat, lon, day) -> (когда взяли, данные)

# коды погоды Open-Meteo → значок и слово
CODES = [
    ((0,), "☀️", "ясно", "sun"), ((1,), "🌤", "малооблачно", "partly"), ((2,), "⛅️", "облачно", "partly"),
    ((3,), "☁️", "пасмурно", "cloud"), ((45, 48), "🌫", "туман", "fog"), ((51, 53, 55, 56, 57), "🌦", "морось", "drizzle"),
    ((61, 63, 65, 66, 67, 80, 81, 82), "🌧", "дождь", "rain"), ((71, 73, 75, 77, 85, 86), "🌨", "снег", "snow"),
    ((95, 96, 99), "⛈", "гроза", "storm"),
]


def _get(url: str, timeout=8):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def geocode(place: str) -> tuple[float, float]:
    place = (place or "").strip()
    if not place:
        return MOSCOW
    cache = db.get("geo_cache", {}) or {}
    key = place.lower()
    if key in cache:
        return tuple(cache[key])
    pt = MOSCOW
    try:
        q = urllib.parse.urlencode({"q": f"{place}, Москва", "format": "json", "limit": 1, "accept-language": "ru"})
        res = _get("https://nominatim.openstreetmap.org/search?" + q)
        if res:
            lat, lon = float(res[0]["lat"]), float(res[0]["lon"])
            # слишком далеко от Москвы — скорее всего, нашлось не то
            if abs(lat - MOSCOW[0]) < 1.5 and abs(lon - MOSCOW[1]) < 2.5:
                pt = (lat, lon)
    except Exception:
        return MOSCOW  # сеть подвела — не запоминаем, попробуем в другой раз
    cache[key] = list(pt)
    db.put("geo_cache", dict(list(cache.items())[-300:]))
    return pt


def _hourly(lat: float, lon: float, day: str):
    k = (round(lat, 3), round(lon, 3), day)
    hit = _cache.get(k)
    if hit and time.time() - hit[0] < 3600:
        return hit[1]
    q = urllib.parse.urlencode({
        "latitude": lat, "longitude": lon, "timezone": "Europe/Moscow", "start_date": day, "end_date": day,
        "hourly": "temperature_2m,apparent_temperature,precipitation_probability,weather_code,wind_speed_10m,is_day",
        "wind_speed_unit": "ms",
    })
    data = _get("https://api.open-meteo.com/v1/forecast?" + q)["hourly"]
    _cache[k] = (time.time(), data)
    return data


def forecast(day: str, start: str | None, place: str = "") -> dict | None:
    """Погода на начало съёмки (или на полдень, если время не задано). None — прогноза ещё нет."""
    try:
        d = date.fromisoformat(day)
    except ValueError:
        return None
    left = (d - date.today()).days
    if left < 0 or left > 15:
        return None
    hour = int(start.split(":")[0]) if start else 12
    try:
        lat, lon = geocode(place)
        h = _hourly(lat, lon, day)
        i = h["time"].index(f"{day}T{hour:02d}:00")
    except Exception:
        return None
    code = h["weather_code"][i]
    icon, word, kind = "🌡", "", "cloud"
    for codes, ic, w, k in CODES:
        if code in codes:
            icon, word, kind = ic, w, k
            break
    temps = [x for x in h["temperature_2m"] if x is not None]
    t = h["temperature_2m"][i]
    feels = h["apparent_temperature"][i]
    out = {
        "icon": icon, "word": word,
        "temp": round(t), "feels": round(feels),
        "wind": round(h["wind_speed_10m"][i]),
        "rain": h["precipitation_probability"][i],
        "hour": f"{hour:02d}:00",
        "kind": kind, "day": bool(h.get("is_day", [1] * 24)[i]),
        "lo": round(min(temps)) if temps else None, "hi": round(max(temps)) if temps else None,
    }
    out["text"] = short(out)
    return out


def _deg(t: int) -> str:
    return f"+{t}°" if t > 0 else f"{t}°"


def short(w: dict) -> str:
    parts = [f"{w['icon']} {_deg(w['temp'])}"]
    if abs(w["feels"] - w["temp"]) >= 3:
        parts[0] += f" (ощущ. {_deg(w['feels'])})"
    if w.get("word"):
        parts.append(w["word"])
    if w["wind"] >= 5:
        parts.append(f"ветер {w['wind']} м/с")
    if w.get("rain") is not None and w["rain"] >= 30:
        parts.append(f"осадки {w['rain']}%")
    return " · ".join(parts)


def for_shoots(shoots: list[dict]) -> dict:
    """Прогноз для всех уличных съёмок списка: {id: прогноз}."""
    out = {}
    for s in shoots:
        if s.get("venue") == "out":
            w = forecast(s["date"], s.get("start"), s.get("place", ""))
            if w:
                out[str(s["id"])] = w
    return out
