"""Иконка «Съёмок»: неоновая камера прямо на зелёном фоне с лучами, без рамки.
Запуск: python make_icon.py → Semki/Assets.xcassets/AppIcon.appiconset/icon.png и icon_preview.png"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 1024
K = 4                      # рисуем крупнее и уменьшаем — ровные края
W = S * K
HERE = Path(__file__).parent


def background() -> Image.Image:
    bg = Image.new("RGB", (S, S), (3, 18, 16))
    # мягкое пятно цвета в центре
    glow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(glow).ellipse((150, 150, 874, 874), fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(190))
    bg = Image.composite(Image.new("RGB", (S, S), (16, 88, 72)), bg, glow)
    # два перекрещенных луча света
    rays = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(rays)
    d.line((-100, 1124, 1124, -100), fill=255, width=150)
    d.line((-100, -100, 1124, 1124), fill=200, width=120)
    rays = rays.filter(ImageFilter.GaussianBlur(70))
    bg = Image.composite(Image.new("RGB", (S, S), (150, 225, 205)), bg, rays.point(lambda v: int(v * 0.75)))
    # затемнение по углам
    vig = Image.new("L", (S, S), 0)
    ImageDraw.Draw(vig).ellipse((-180, -180, S + 180, S + 180), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(160))
    return Image.composite(bg, Image.new("RGB", (S, S), (0, 8, 7)), vig)


def camera_mask() -> Image.Image:
    """Контур камеры белым по чёрному, в масштабе W."""
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    sc = 1.4 * K                  # крупнее, чем было: камера занимает почти весь значок
    cx, cy = W / 2, W / 2 + 18 * K

    def p(x, y):                  # координаты старого рисунка (центр 512, 560) → новые
        return cx + (x - 512) * sc, cy + (y - 560) * sc

    lw = int(9 * sc)
    # корпус
    a, b = p(316, 432), p(712, 696)
    d.rounded_rectangle((*a, *b), radius=int(46 * sc), outline=255, width=lw)
    # горб видоискателя: стенки доходят до линии корпуса; линию под горбом и хвостики стенок стираем
    a, b = p(422, 384), p(554, 450)
    d.rounded_rectangle((*a, *b), radius=int(14 * sc), outline=255, width=lw)
    a, b = p(422 + 9, 420), p(554 - 9, 441)
    d.rectangle((*a, *b), fill=0)
    a, b = p(418, 441), p(558, 452)
    d.rectangle((*a, *b), fill=0)
    # объектив
    for r, w in ((108, 9), (64, 5)):
        a, b = p(512 - r, 566 - r), p(512 + r, 566 + r)
        d.ellipse((*a, *b), outline=255, width=int(w * sc))
    # блик на объективе
    a, b = p(474, 526), p(530, 582)
    d.arc((*a, *b), 200, 260, fill=255, width=int(5 * sc))
    # кнопка спуска
    a, b = p(350, 405), p(392, 413)
    d.rounded_rectangle((*a, *b), radius=int(4 * sc), fill=255)
    return m.resize((S, S), Image.LANCZOS)


def main():
    bg = background()
    cam = camera_mask()
    # свечение
    halo = cam.filter(ImageFilter.GaussianBlur(18)).point(lambda v: min(255, int(v * 1.6)))
    bg = Image.composite(Image.new("RGB", (S, S), (120, 240, 200)), bg, halo.point(lambda v: int(v * 0.55)))
    bg = Image.composite(Image.new("RGB", (S, S), (236, 255, 248)), bg, cam)
    # зелёный огонёк записи
    dot = Image.new("L", (S * K, S * K), 0)
    sc = 1.4 * K
    x, y = S * K / 2 + (662 - 512) * sc, S * K / 2 + 18 * K + (482 - 560) * sc
    r = 15 * sc
    ImageDraw.Draw(dot).ellipse((x - r, y - r, x + r, y + r), fill=255)
    dot = dot.resize((S, S), Image.LANCZOS)
    bg = Image.composite(Image.new("RGB", (S, S), (150, 240, 170)), bg, dot)
    out = HERE / "Semki/Assets.xcassets/AppIcon.appiconset/icon.png"
    bg.save(out)
    # просмотр: как будет выглядеть со скруглением айфона
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, S - 1, S - 1), radius=230, fill=255)
    prev = Image.new("RGB", (S + 80, S + 80), (30, 30, 30))
    prev.paste(bg, (40, 40), mask)
    prev.save(HERE / "icon_preview.png")
    print("ok", out)


if __name__ == "__main__":
    main()
