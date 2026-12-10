"""Подписка для штатного Календаря айфона: съёмки + пары."""
from datetime import date, datetime, timedelta

import db
import schedule as sch


def _esc(s: str) -> str:
    return (s or "").replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")


def _dt(d: str, hhmm: str) -> str:
    return d.replace("-", "") + "T" + hhmm.replace(":", "") + "00"


def _fold(line: str) -> str:
    out, b = [], line.encode()
    while len(b) > 74:
        cut = 74
        while (b[cut] & 0xC0) == 0x80:
            cut -= 1
        out.append(b[:cut].decode())
        b = b[cut:]
    out.append(b.decode())
    return "\r\n ".join(out)


def build(with_pairs: bool = True) -> str:
    stamp = datetime.utcnow().strftime("%Y%m%dT%H%M%SZ")
    L = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//slava//semki//RU", "CALSCALE:GREGORIAN",
         "METHOD:PUBLISH", "X-WR-CALNAME:Съёмки", "X-WR-TIMEZONE:Europe/Moscow",
         "REFRESH-INTERVAL;VALUE=DURATION:PT15M", "X-PUBLISHED-TTL:PT15M",
         "BEGIN:VTIMEZONE", "TZID:Europe/Moscow", "BEGIN:STANDARD", "DTSTART:19700101T000000",
         "TZOFFSETFROM:+0300", "TZOFFSETTO:+0300", "TZNAME:MSK", "END:STANDARD", "END:VTIMEZONE"]
    for s in db.all_shoots():
        L += ["BEGIN:VEVENT", f"UID:shoot-{s['id']}@semki", f"DTSTAMP:{stamp}"]
        if s.get("start"):
            a, b = sch.shoot_span(s)
            L.append(f"DTSTART;TZID=Europe/Moscow:{_dt(s['date'], s['start'])}")
            end = s.get("end") or sch.from_min(min(b, 23 * 60 + 59))
            L.append(f"DTEND;TZID=Europe/Moscow:{_dt(s['date'], end)}")
        else:
            d = date.fromisoformat(s["date"])
            L.append(f"DTSTART;VALUE=DATE:{d.strftime('%Y%m%d')}")
            L.append(f"DTEND;VALUE=DATE:{(d + timedelta(days=1)).strftime('%Y%m%d')}")
        title = "📷 " + s["title"] + (f" · {s['kind']}" if s.get("kind") else "")
        L.append("SUMMARY:" + _esc(title))
        if s.get("place"):
            L.append("LOCATION:" + _esc(s["place"]))
        desc = []
        if s.get("client"):
            desc.append("С кем: " + s["client"])
        if s.get("gear"):
            desc.append("Взять: " + ", ".join(s["gear"]))
        if s.get("note"):
            desc.append(s["note"])
        if s.get("deadline"):
            desc.append("Сдать до " + sch.human_date(date.fromisoformat(s["deadline"])))
        if desc:
            L.append("DESCRIPTION:" + _esc("\n".join(desc)))
        L += ["BEGIN:VALARM", "ACTION:DISPLAY", "TRIGGER:-PT2H", "DESCRIPTION:" + _esc(s["title"]), "END:VALARM",
              "END:VEVENT"]
    for s in db.all_shoots():
        if s.get("edit_date"):
            L += ["BEGIN:VEVENT", f"UID:edit-{s['id']}@semki", f"DTSTAMP:{stamp}"]
            if s.get("edit_start"):
                a, b = sch.edit_span(s)
                L.append(f"DTSTART;TZID=Europe/Moscow:{_dt(s['edit_date'], s['edit_start'])}")
                L.append(f"DTEND;TZID=Europe/Moscow:{_dt(s['edit_date'], sch.from_min(min(b, 23 * 60 + 59)))}")
            else:
                d = date.fromisoformat(s["edit_date"])
                L.append(f"DTSTART;VALUE=DATE:{d.strftime('%Y%m%d')}")
                L.append(f"DTEND;VALUE=DATE:{(d + timedelta(days=1)).strftime('%Y%m%d')}")
            L += ["SUMMARY:" + _esc("✂️ Монтаж · " + s["title"]), "END:VEVENT"]
        if s.get("deadline"):
            d = date.fromisoformat(s["deadline"])
            L += ["BEGIN:VEVENT", f"UID:deadline-{s['id']}@semki", f"DTSTAMP:{stamp}",
                  f"DTSTART;VALUE=DATE:{d.strftime('%Y%m%d')}",
                  f"DTEND;VALUE=DATE:{(d + timedelta(days=1)).strftime('%Y%m%d')}",
                  "SUMMARY:" + _esc("🔴 Сдать · " + s["title"]), "TRANSP:TRANSPARENT",
                  "BEGIN:VALARM", "ACTION:DISPLAY", "TRIGGER:-PT15H",
                  "DESCRIPTION:" + _esc("Завтра сдавать: " + s["title"]), "END:VALARM", "END:VEVENT"]
    if with_pairs:
        t = sch.today()
        for d in sch.date_range(t - timedelta(days=14), t + timedelta(days=120)):
            for p in sch.pairs_for(d):
                L += ["BEGIN:VEVENT", f"UID:pair-{d.isoformat()}-{p['n']}@semki", f"DTSTAMP:{stamp}",
                      f"DTSTART;TZID=Europe/Moscow:{_dt(d.isoformat(), p['start'])}",
                      f"DTEND;TZID=Europe/Moscow:{_dt(d.isoformat(), p['end'])}",
                      f"SUMMARY:{p['n']} пара", "TRANSP:OPAQUE", "END:VEVENT"]
    L.append("END:VCALENDAR")
    return "\r\n".join(_fold(x) for x in L) + "\r\n"
