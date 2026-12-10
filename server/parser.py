"""Разбор сообщения в съёмку моделью Claude."""
import os
from datetime import timedelta

import anthropic
from pydantic import BaseModel, Field

import schedule as sch

MODEL = os.environ.get("SHOOTS_MODEL", "claude-opus-5-5")
client = anthropic.AsyncAnthropic()


class Shoot(BaseModel):
    date: str = Field(description="Дата съёмки YYYY-MM-DD")
    start: str | None = Field(description="Начало HH:MM или null, если время не названо")
    end: str | None = Field(description="Конец HH:MM или null")
    title: str = Field(description="Короткое название: кто/что снимаем, 2–5 слов")
    kind: str = Field(description="Тип съёмки: портрет, репортаж, клип, интервью, свадьба, предметка, видео, фото и т.п.; пусто, если непонятно")
    place: str = Field(description="Место/адрес; пусто, если нет")
    client: str = Field(description="Заказчик или с кем съёмка; пусто, если нет")
    gear: list[str] = Field(description="Что взять из техники, если сказано или явно следует (свет, объективы, стаб, петлички)")
    note: str = Field(description="Остальные важные детали коротко: оплата, референсы, дресс-код")


class Parsed(BaseModel):
    shoots: list[Shoot] = Field(description="Найденные съёмки; пусто, если в сообщении нет договорённости о съёмке")
    question: str | None = Field(description="Если не хватает ДАТЫ — короткий вопрос Славе по-русски, иначе null")


SYSTEM = """Ты — помощник фотографа и видеографа Славы, ведёшь его личный календарь съёмок.
Тебе присылают сообщения: его собственные заметки или пересланные переписки с клиентами.
Вытащи из сообщения договорённости о съёмках. Пиши по-русски, коротко, без англицизмов.
Правила:
- Сегодня: {today}. Часовой пояс — Москва. Относительные даты («в субботу», «завтра», «через неделю») считай от сегодня; день недели без даты — ближайший будущий.
- «в 2», «в 3 часа дня» → 14:00/15:00, если по смыслу это день; «в 7 утра» → 07:00.
- Если указана только длительность («на 2 часа») — посчитай конец.
- Если это правка уже существующей съёмки — всё равно верни съёмку целиком с новыми данными.
- Не выдумывай: чего нет в сообщении — оставляй пустым.
Пары Славы на ближайшие дни (чтобы ты понимал контекст «после пар», «в окно»):
{pairs}"""


def _pairs_context() -> str:
    t = sch.today()
    lines = []
    for i in range(8):
        d = t + timedelta(days=i)
        ps = sch.pairs_for(d)
        s = ", ".join(f"{p['n']}) {p['start']}–{p['end']}" for p in ps) or "пар нет"
        lines.append(f"{d.isoformat()} ({sch.DAYS_FULL[d.weekday()]}): {s}")
    return "\n".join(lines)


async def _claude(system: str, content: str) -> Parsed | None:
    if not os.environ.get("ANTHROPIC_API_KEY"):
        return None
    try:
        resp = await client.messages.parse(
            model=MODEL,
            max_tokens=4000,
            output_config={"effort": "low"},
            system=system,
            messages=[{"role": "user", "content": content}],
            output_format=Parsed,
        )
    except anthropic.APIError as e:
        print("Claude:", e)
        return None
    if resp.stop_reason == "refusal":
        return None
    return resp.parsed_output


# Запасные модели с совместимым входом (OpenAI, Groq): ключ, адрес, модель из переменных окружения.
FALLBACKS = [
    ("OPENAI_API_KEY", None, os.environ.get("OPENAI_MODEL", "gpt-5-mini")),
    ("GROQ_API_KEY", "https://api.groq.com/openai/v1", os.environ.get("GROQ_MODEL", "openai/gpt-oss-120b")),
]


async def _compatible(system: str, content: str) -> Parsed | None:
    import json
    from openai import AsyncOpenAI, OpenAIError
    schema = json.dumps(Parsed.model_json_schema(), ensure_ascii=False)
    sys2 = system + "\n\nОтвечай ТОЛЬКО одним объектом JSON по этой схеме:\n" + schema
    for env, base, model in FALLBACKS:
        key = os.environ.get(env)
        if not key:
            continue
        try:
            oc = AsyncOpenAI(api_key=key, base_url=base, timeout=60)
            r = await oc.chat.completions.create(
                model=model,
                response_format={"type": "json_object"},
                messages=[{"role": "system", "content": sys2}, {"role": "user", "content": content}],
            )
            return Parsed.model_validate_json(r.choices[0].message.content)
        except (OpenAIError, ValueError) as e:
            print(f"{env}:", e)
    return None


async def parse(text: str, previous: dict | None = None) -> Parsed | None:
    t = sch.today()
    system = SYSTEM.format(today=f"{t.isoformat()}, {sch.DAYS_FULL[t.weekday()]}", pairs=_pairs_context())
    if previous:
        content = (f"Черновик съёмки (JSON): {previous}\n\nСлава поправляет: {text}\n"
                   "Верни исправленную съёмку целиком.")
    else:
        content = text
    return await _claude(system, content) or await _compatible(system, content)
