#!/usr/bin/env python3
"""Generate the GrowthOS Library series covers.

These are *series* covers, not publisher artwork: a consistent editorial jacket
for the 21 seed books so the shelf reads as a designed library offline.
Users can replace any cover with their own image in the app.
"""
from __future__ import annotations

import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Resources" / "Covers"
SERIF = "/System/Library/Fonts/NewYork.ttf"
SANS = "/System/Library/Fonts/SFNS.ttf"
PAPER = (243, 238, 227)

# route, title, authors, isbn
BOOKS = [
    ("复杂问题与系统思维", "Thinking in Systems", "Donella Meadows", "9781603580557"),
    ("复杂问题与系统思维", "The Fifth Discipline", "Peter M. Senge", "9780385517256"),
    ("复杂问题与系统思维", "The Model Thinker", "Scott E. Page", "9780465094622"),
    ("逻辑、因果与判断", "The Book of Why", "Judea Pearl · Dana Mackenzie", "9780465097609"),
    ("逻辑、因果与判断", "Superforecasting", "Philip E. Tetlock · Dan Gardner", "9780804136693"),
    ("逻辑、因果与判断", "The Scout Mindset", "Julia Galef", "9780735217553"),
    ("表达与写作", "The Pyramid Principle", "Barbara Minto", "9781292372266"),
    ("表达与写作", "On Writing Well", "William Zinsser", "9780060891541"),
    ("表达与写作", "Made to Stick", "Chip Heath · Dan Heath", "9781400064281"),
    ("金融、商业与经济", "Business Adventures", "John Brooks", "9781440673498"),
    ("金融、商业与经济", "The Outsiders", "William N. Thorndike", "9781422162675"),
    ("金融、商业与经济", "The Most Important Thing", "Howard Marks", "9780231153683"),
    ("执行与组织", "The Effective Executive", "Peter F. Drucker", "9780060833459"),
    ("执行与组织", "High Output Management", "Andrew S. Grove", "9780679762881"),
    ("执行与组织", "Atomic Habits", "James Clear", "9780735211292"),
    ("历史、社会与世界认知", "Sapiens", "Yuval Noah Harari", "9780062316097"),
    ("历史、社会与世界认知", "Factfulness", "Hans Rosling", "9781250123565"),
    ("历史、社会与世界认知", "The Beginning of Infinity", "David Deutsch", "9780143121350"),
    ("健康、运动与生活", "Why We Sleep", "Matthew Walker", "9781501144318"),
    ("健康、运动与生活", "Outlive", "Peter Attia · Bill Gifford", "9780593236598"),
    ("健康、运动与生活", "The Joy of Movement", "Kelly McGonigal", "9780525534129"),
]

PALETTES = [
    ((47, 74, 69), (36, 58, 54)),
    ((62, 77, 90), (46, 59, 70)),
    ((108, 75, 58), (84, 57, 44)),
    ((75, 68, 85), (57, 51, 66)),
    ((77, 86, 67), (58, 66, 50)),
    ((107, 90, 63), (83, 69, 47)),
    ((45, 72, 68), (32, 54, 51)),
]

W, H = 600, 900
S = 2


def wrap(draw, text, font, max_width):
    words = text.split()
    lines, current = [], ""
    for word in words:
        trial = (current + " " + word).strip()
        if draw.textlength(trial, font=font) <= max_width:
            current = trial
        else:
            if current:
                lines.append(current)
            current = word
    if current:
        lines.append(current)
    return lines


def gradient(size, top, bottom):
    w, h = size
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(3))
        d.line([(0, y), (w, y)], fill=c)
    return img


def motif(draw, route, w, h):
    ink = (243, 238, 227, 26)
    accent = (190, 140, 84, 48)
    if route == 0:  # concentric arcs
        cx, cy = w * 0.82, h * 0.24
        for i in range(1, 8):
            r = w * 0.10 * i
            draw.arc([cx - r, cy - r, cx + r, cy + r], 90, 260, fill=ink, width=2)
    elif route == 1:  # branching rules
        for i in range(7):
            y = h * 0.55 + i * 26
            draw.line([(w * 0.10, y), (w * 0.68 - i * 18, y)], fill=ink, width=1)
        draw.line([(w * 0.68, h * 0.55), (w * 0.68, h * 0.55 + 6 * 26)], fill=accent, width=2)
    elif route == 2:  # editorial rules
        for i in range(9):
            y = h * 0.58 + i * 22
            draw.line([(w * 0.10, y), (w * 0.70 if i % 3 else w * 0.52, y)], fill=ink, width=1)
    elif route == 3:  # dot grid
        for row in range(6):
            for col in range(7):
                x, y = w * 0.14 + col * w * 0.11, h * 0.58 + row * h * 0.045
                draw.ellipse([x - 1.5, y - 1.5, x + 1.5, y + 1.5], fill=ink)
    elif route == 4:  # ascending bars
        heights = [0.05, 0.08, 0.11, 0.16, 0.22]
        for i, ht in enumerate(heights):
            x = w * 0.14 + i * w * 0.13
            draw.rectangle([x, h * 0.78 - h * ht, x + w * 0.07, h * 0.78], fill=ink)
    elif route == 5:  # contours
        for i in range(6):
            y = h * 0.55 + i * 34
            points = []
            for x in range(int(w * 0.1), int(w * 0.9), 8):
                yy = y + 10 * __import__("math").sin((x / w) * 7 + i)
                points.append((x, yy))
            draw.line(points, fill=ink, width=1)
    else:  # wave
        for i in range(5):
            y = h * 0.55 + i * 36
            points = []
            for x in range(int(w * 0.1), int(w * 0.9), 8):
                yy = y + 14 * __import__("math").sin((x / w) * 9 + i * 0.8)
                points.append((x, yy))
            draw.line(points, fill=ink if i % 2 else accent, width=1)


def make(route, title, authors, isbn, index):
    w, h = W * S, H * S
    top, bottom = PALETTES[route]
    img = gradient((w, h), top, bottom).convert("RGBA")

    # paper grain
    rng = random.Random(hash(isbn) & 0xFFFFFFFF)
    grain = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grain)
    for _ in range(w * h // 900):
        gd.point((rng.randrange(w), rng.randrange(h)), fill=(255, 255, 255, 6))
    img.alpha_composite(grain)

    draw = ImageDraw.Draw(img)
    motif(draw, route, w, h)

    # border
    draw.rectangle([34 * S, 34 * S, w - 34 * S, h - 34 * S], outline=(243, 238, 227, 28), width=1)

    # route label
    label = "GROWTHOS LIBRARY  ·  " + str(route + 1).zfill(2)
    draw.text((56 * S, 62 * S), label, font=ImageFont.truetype(SANS, 12 * S), fill=(236, 226, 208, 190))

    # title
    size = 62 if len(title) < 26 else 54
    font = ImageFont.truetype(SERIF, size * S)
    lines = wrap(draw, title, font, w - 112 * S)
    if len(lines) > 4:
        size = 50
        font = ImageFont.truetype(SERIF, size * S)
        lines = wrap(draw, title, font, w - 112 * S)
    y = 150 * S
    for line in lines:
        draw.text((56 * S, y), line, font=font, fill=PAPER + (255,))
        y += int(size * 1.18) * S

    # author + footer
    draw.line([(56 * S, 790 * S), (w - 56 * S, 790 * S)], fill=(243, 238, 227, 60), width=1)
    draw.text((56 * S, 812 * S), authors.upper(), font=ImageFont.truetype(SANS, 12 * S), fill=(243, 238, 227, 205))
    draw.text((w - 56 * S, 848 * S), "GROWTHOS LIBRARY", anchor="ra",
              font=ImageFont.truetype(SANS, 9 * S), fill=(243, 238, 227, 120))

    img = img.convert("RGB").resize((W, H), Image.LANCZOS)
    return img


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    route_index = {name: i for i, name in enumerate(sorted({b[0] for b in BOOKS}, key=lambda n: [
        "复杂问题与系统思维", "逻辑、因果与判断", "表达与写作", "金融、商业与经济",
        "执行与组织", "历史、社会与世界认知", "健康、运动与生活"].index(n)))}
    for label, title, authors, isbn in BOOKS:
        make(route_index[label], title, authors, isbn, 0).save(OUT / f"{isbn}.jpg", quality=88)
    print(f"generated {len(BOOKS)} covers -> {OUT}")
