#!/usr/bin/env python3
"""
Genera el poster (imagen) de cada emote 3D de mascota: figura del GLB sobre un fondo alusivo.

Salida: assets/pets/emotes/thumbs/{key}.webp (512x512). Es lo que usan el teclado, el chat y la hoja de mascota
mientras (o en vez de) cargar el modelo 3D.

Requisitos: pip install playwright pillow  (usa Google Chrome instalado, no descarga navegadores).
Uso:
    python scripts/render_emote_posters.py            # todos
    python scripts/render_emote_posters.py trex puffin # solo algunos
"""
from __future__ import annotations

import http.server
import io
import math
import random
import socketserver
import sys
import threading
from functools import partial
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
EMOTES = ROOT / "assets" / "pets" / "emotes"
OUT = EMOTES / "thumbs"
SIZE = 512
MODEL_VIEWER = "https://ajax.googleapis.com/ajax/libs/model-viewer/4.0.0/model-viewer.min.js"


# --------------------------------------------------------------------------- escenas (SVG)
def rnd(key: str, salt: str = "") -> random.Random:
    return random.Random(key + salt)


def stars(r: random.Random, n=46, y_max=330, color="#fff"):
    out = []
    for _ in range(n):
        x, y = r.uniform(0, SIZE), r.uniform(0, y_max)
        s = r.choice([1, 1, 1.4, 1.8, 2.4])
        o = r.uniform(.35, .95)
        out.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{s}" fill="{color}" opacity="{o:.2f}"/>')
    return "".join(out)


def moon(x=392, y=96, rad=44, color="#fef9c3", glow="#fde68a"):
    return (
        f'<circle cx="{x}" cy="{y}" r="{rad * 2.4}" fill="url(#glow_{glow[1:]})" opacity=".55"/>'
        f'<circle cx="{x}" cy="{y}" r="{rad}" fill="{color}"/>'
        f'<circle cx="{x - rad * .3}" cy="{y - rad * .15}" r="{rad * .2}" fill="#000" opacity=".06"/>'
        f'<circle cx="{x + rad * .25}" cy="{y + rad * .3}" r="{rad * .28}" fill="#000" opacity=".05"/>'
    )


def sun(x=390, y=150, rad=54, color="#fde68a", glow="#fb923c"):
    return (
        f'<circle cx="{x}" cy="{y}" r="{rad * 2.6}" fill="url(#glow_{glow[1:]})" opacity=".6"/>'
        f'<circle cx="{x}" cy="{y}" r="{rad}" fill="{color}"/>'
    )


def clouds(r: random.Random, n=4, color="#fff", opacity=.85, y_min=40, y_max=230):
    out = []
    for _ in range(n):
        cx, cy = r.uniform(40, 470), r.uniform(y_min, y_max)
        sc = r.uniform(.7, 1.3)
        parts = [(0, 0, 46), (-38, 10, 32), (40, 12, 34), (14, -18, 30)]
        g = "".join(
            f'<ellipse cx="{cx + dx * sc:.0f}" cy="{cy + dy * sc:.0f}" rx="{rx * sc:.0f}" ry="{rx * .62 * sc:.0f}"/>'
            for dx, dy, rx in parts
        )
        out.append(f'<g fill="{color}" opacity="{opacity}" filter="url(#soft)">{g}</g>')
    return "".join(out)


def hills(color, y=380, amp=34, seed="h", opacity=1.0):
    r = random.Random(seed)
    pts = []
    n = 6
    for i in range(n + 1):
        pts.append((i * SIZE / n, y + r.uniform(-amp, amp)))
    d = f"M0 {SIZE} L0 {pts[0][1]:.0f} "
    for i in range(1, len(pts)):
        px, py = pts[i - 1]
        x, yy = pts[i]
        d += f"C{px + 60:.0f} {py:.0f} {x - 60:.0f} {yy:.0f} {x:.0f} {yy:.0f} "
    d += f"L{SIZE} {SIZE} Z"
    return f'<path d="{d}" fill="{color}" opacity="{opacity}"/>'


def mountains(color, y=330, seed="m", opacity=1.0, snow=False):
    r = random.Random(seed)
    d = f"M0 {SIZE} L0 {y + 30} "
    x = 0
    peaks = []
    while x < SIZE + 80:
        px = x + r.uniform(70, 130)
        py = y - r.uniform(30, 120)
        peaks.append((px, py))
        d += f"L{px:.0f} {py:.0f} L{px + r.uniform(40, 80):.0f} {y + r.uniform(0, 40):.0f} "
        x = px + 60
    d += f"L{SIZE} {SIZE} Z"
    out = f'<path d="{d}" fill="{color}" opacity="{opacity}"/>'
    if snow:
        for px, py in peaks:
            out += f'<path d="M{px - 18:.0f} {py + 26:.0f} L{px:.0f} {py:.0f} L{px + 18:.0f} {py + 26:.0f} Q{px:.0f} {py + 18:.0f} {px - 18:.0f} {py + 26:.0f}Z" fill="#fff" opacity=".85"/>'
    return out


def volcano(x=380, y=300, w=190, h=150, lava="#fb923c", body="#3b1d1d"):
    return (
        f'<path d="M{x - w / 2} {y + h} L{x - 26} {y} L{x + 26} {y} L{x + w / 2} {y + h} Z" fill="{body}"/>'
        f'<path d="M{x - 26} {y} Q{x} {y + 14} {x + 26} {y} L{x + 14} {y - 8} L{x - 14} {y - 8}Z" fill="{lava}"/>'
        f'<circle cx="{x}" cy="{y - 18}" r="36" fill="url(#glow_{lava[1:]})" opacity=".75"/>'
    )


def dunes(c1, c2, y=380):
    return (
        f'<path d="M0 {SIZE} L0 {y + 20} Q130 {y - 40} 260 {y + 10} T{SIZE} {y - 6} L{SIZE} {SIZE} Z" fill="{c1}"/>'
        f'<path d="M0 {SIZE} L0 {y + 70} Q170 {y + 10} 340 {y + 62} T{SIZE} {y + 40} L{SIZE} {SIZE} Z" fill="{c2}"/>'
    )


def waves(color, y=400, opacity=.9, layers=3):
    out = []
    for i in range(layers):
        yy = y + i * 28
        out.append(
            f'<path d="M0 {SIZE} L0 {yy} Q64 {yy - 18} 128 {yy} T256 {yy} T384 {yy} T512 {yy} L512 {SIZE} Z" '
            f'fill="{color}" opacity="{opacity - i * .18:.2f}"/>'
        )
    return "".join(out)


def bubbles(r: random.Random, n=22, color="#fff"):
    out = []
    for _ in range(n):
        x, y = r.uniform(10, 500), r.uniform(10, 500)
        s = r.uniform(3, 14)
        out.append(
            f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{s:.1f}" fill="none" stroke="{color}" stroke-width="1.6" opacity="{r.uniform(.25, .7):.2f}"/>'
            f'<circle cx="{x - s * .3:.0f}" cy="{y - s * .3:.0f}" r="{s * .22:.1f}" fill="{color}" opacity=".6"/>'
        )
    return "".join(out)


def rays(color="#fff", opacity=.18, n=7, origin=(256, -40)):
    out = []
    for i in range(n):
        a = -40 + i * (80 / (n - 1))
        out.append(
            f'<polygon points="{origin[0]},{origin[1]} {origin[0] - 38},{SIZE + 40} {origin[0] + 38},{SIZE + 40}" '
            f'fill="{color}" opacity="{opacity * .7:.2f}" filter="url(#soft2)" transform="rotate({a} {origin[0]} {origin[1]})"/>'
        )
    return "".join(out)


def leaves(r: random.Random, colors, n=14):
    out = []
    for _ in range(n):
        side = r.choice([0, 1])
        x = r.uniform(-20, 130) if side == 0 else r.uniform(380, 530)
        y = r.uniform(-20, 330)
        rot = r.uniform(-70, 70) + (0 if side == 0 else 180)
        s = r.uniform(60, 130)
        c = r.choice(colors)
        out.append(
            f'<path d="M0 0 C{s * .3:.0f} {-s * .35:.0f} {s * .8:.0f} {-s * .25:.0f} {s:.0f} 0 '
            f'C{s * .8:.0f} {s * .25:.0f} {s * .3:.0f} {s * .35:.0f} 0 0Z" fill="{c}" opacity="{r.uniform(.55, .95):.2f}" '
            f'transform="translate({x:.0f} {y:.0f}) rotate({rot:.0f})"/>'
        )
    return "".join(out)


def snow(r: random.Random, n=60, color="#fff"):
    out = []
    for _ in range(n):
        x, y = r.uniform(0, SIZE), r.uniform(0, SIZE)
        s = r.choice([1.4, 1.8, 2.4, 3, 4])
        out.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{s}" fill="{color}" opacity="{r.uniform(.45, .95):.2f}"/>')
    return "".join(out)


def firs(color, y=400, seed="f", opacity=1.0, count=7):
    r = random.Random(seed)
    out = []
    for i in range(count):
        x = (i + .5) * SIZE / count + r.uniform(-18, 18)
        h = r.uniform(110, 190)
        w = h * .5
        base = y + r.uniform(0, 30)
        tiers = "".join(
            f'<path d="M{x - w * (1 - t * .22) / 2:.0f} {base - h * t * .3:.0f} L{x:.0f} {base - h * (t * .3 + .42):.0f} L{x + w * (1 - t * .22) / 2:.0f} {base - h * t * .3:.0f}Z"/>'
            for t in range(3)
        )
        out.append(f'<g fill="{color}" opacity="{opacity}">{tiers}<rect x="{x - 4:.0f}" y="{base - 4:.0f}" width="8" height="14"/></g>')
    return "".join(out)


def bokeh(r: random.Random, colors, n=26, y_min=0, y_max=SIZE, rmin=8, rmax=34):
    out = []
    for _ in range(n):
        x, y = r.uniform(0, SIZE), r.uniform(y_min, y_max)
        s = r.uniform(rmin, rmax)
        c = r.choice(colors)
        out.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{s:.0f}" fill="{c}" opacity="{r.uniform(.12, .5):.2f}" filter="url(#soft2)"/>')
    return "".join(out)


def string_lights(colors, y=70, seed="l"):
    r = random.Random(seed)
    d = f"M-10 {y} Q130 {y + 60} 256 {y + 8} T522 {y + 14}"
    out = [f'<path d="{d}" stroke="#1f2937" stroke-width="2" fill="none" opacity=".8"/>']
    n = 12
    for i in range(n):
        t = i / (n - 1)
        x = -10 + t * 532
        yy = y + 8 + math.sin(t * math.pi * 2.2) * 26 + 14
        c = colors[i % len(colors)]
        out.append(f'<circle cx="{x:.0f}" cy="{yy:.0f}" r="7" fill="{c}"/><circle cx="{x:.0f}" cy="{yy:.0f}" r="22" fill="{c}" opacity=".28" filter="url(#soft2)"/>')
    return "".join(out)


def confetti(r: random.Random, colors, n=44):
    out = []
    for _ in range(n):
        x, y = r.uniform(0, SIZE), r.uniform(0, SIZE)
        w, h = r.uniform(5, 12), r.uniform(3, 7)
        out.append(
            f'<rect x="{x:.0f}" y="{y:.0f}" width="{w:.0f}" height="{h:.0f}" rx="1.5" fill="{r.choice(colors)}" '
            f'opacity="{r.uniform(.6, 1):.2f}" transform="rotate({r.uniform(0, 180):.0f} {x:.0f} {y:.0f})"/>'
        )
    return "".join(out)


def notes(r: random.Random, color="#fff", n=7):
    out = []
    for _ in range(n):
        x, y = r.uniform(30, 480), r.uniform(30, 260)
        s = r.uniform(.8, 1.7)
        out.append(
            f'<g fill="{color}" opacity="{r.uniform(.35, .8):.2f}" transform="translate({x:.0f} {y:.0f}) scale({s:.2f}) rotate({r.uniform(-20, 20):.0f})">'
            f'<ellipse cx="0" cy="22" rx="9" ry="6.5"/><rect x="7" y="-10" width="3" height="32"/>'
            f'<path d="M10 -10 Q26 -4 22 12 Q20 4 10 2Z"/></g>'
        )
    return "".join(out)


def spotlight(color="#fff", opacity=.22, x=256):
    return (
        f'<polygon points="{x - 18},-10 {x + 18},-10 {x + 190},{SIZE} {x - 190},{SIZE}" fill="{color}" opacity="{opacity}" filter="url(#soft)"/>'
        f'<ellipse cx="{x}" cy="{SIZE - 70}" rx="190" ry="34" fill="{color}" opacity="{opacity * .9}" filter="url(#soft)"/>'
    )


def acacia(x=120, y=360, color="#3a2314"):
    return (
        f'<path d="M{x} {y + 80} L{x + 4} {y + 10} Q{x + 2} {y - 8} {x - 6} {y - 18}" stroke="{color}" stroke-width="7" fill="none"/>'
        f'<ellipse cx="{x}" cy="{y - 20}" rx="82" ry="22" fill="{color}"/>'
        f'<ellipse cx="{x - 40}" cy="{y - 8}" rx="42" ry="12" fill="{color}"/>'
    )


def reeds(color="#365314", seed="r"):
    r = random.Random(seed)
    out = []
    for i in range(18):
        x = r.choice([r.uniform(0, 120), r.uniform(390, 512)])
        h = r.uniform(90, 190)
        out.append(f'<path d="M{x:.0f} {SIZE} Q{x + r.uniform(-14, 14):.0f} {SIZE - h / 2:.0f} {x + r.uniform(-18, 18):.0f} {SIZE - h:.0f}" stroke="{color}" stroke-width="{r.uniform(3, 6):.1f}" fill="none"/>')
    return "".join(out)


def ice_crystals(r: random.Random, n=9, color="#fff"):
    out = []
    for _ in range(n):
        x, y = r.uniform(10, 500), r.uniform(10, 330)
        s = r.uniform(10, 24)
        arms = "".join(
            f'<line x1="0" y1="0" x2="{s * math.cos(a):.1f}" y2="{s * math.sin(a):.1f}"/>'
            for a in [i * math.pi / 3 for i in range(6)]
        )
        out.append(f'<g transform="translate({x:.0f} {y:.0f})" stroke="{color}" stroke-width="1.8" opacity="{r.uniform(.4, .8):.2f}" stroke-linecap="round">{arms}</g>')
    return "".join(out)


def rink_lines(color="#fff"):
    return (
        f'<ellipse cx="256" cy="450" rx="250" ry="52" fill="none" stroke="{color}" stroke-width="2.4" opacity=".5"/>'
        f'<path d="M20 470 Q150 430 256 460 T496 440" stroke="{color}" stroke-width="2" fill="none" opacity=".4"/>'
        f'<path d="M0 490 Q130 458 270 484 T512 470" stroke="{color}" stroke-width="2" fill="none" opacity=".3"/>'
    )


def steam(color="#fff"):
    out = []
    for dx in (-30, 0, 30):
        out.append(f'<path d="M{110 + dx} 330 q-16 -26 0 -52 t0 -52 t0 -40" stroke="{color}" stroke-width="7" fill="none" opacity=".18" stroke-linecap="round" filter="url(#soft)"/>')
    return "".join(out)


# --------------------------------------------------------------------------- temas por emote
def scene(key: str) -> tuple[str, str, str, str]:
    """-> (css background, defs svg, shapes svg, ground color)."""
    r = rnd(key)
    glow_ids = set()

    def G(c):  # registra el glow necesario
        glow_ids.add(c)
        return c

    def build(bg, svg, ground="rgba(0,0,0,.35)", glows=()):
        defs = "".join(
            f'<radialGradient id="glow_{g[1:]}"><stop offset="0" stop-color="{g}" stop-opacity=".9"/><stop offset="1" stop-color="{g}" stop-opacity="0"/></radialGradient>'
            for g in set(glows)
        )
        return bg, defs, svg, ground

    themes: dict[str, tuple] = {}

    # --- aves (pack animal013)
    themes["puffin"] = build(
        "linear-gradient(180deg,#38bdf8 0%,#7dd3fc 48%,#e0f2fe 100%)",
        clouds(rnd(key, "c"), 4) + sun(400, 110, 40, "#fef3c7", "#fde68a") + waves("#0ea5e9", 392, .9, 3), glows=["#fde68a"])
    themes["frigatebird"] = build(
        "linear-gradient(180deg,#7c3aed 0%,#ec4899 45%,#fb923c 78%,#fde68a 100%)",
        sun(256, 330, 62, "#fff7ed", "#fde68a") + clouds(rnd(key, "c"), 4, "#fecdd3", .7, 60, 280) + waves("#be185d", 410, .8, 2), glows=["#fde68a"])
    themes["gouldian_finch"] = build(
        "linear-gradient(180deg,#a5f3fc 0%,#fef9c3 70%,#bbf7d0 100%)",
        clouds(rnd(key, "c"), 3) + hills("#4ade80", 390, 24, key) + hills("#22c55e", 440, 20, key + "2")
        + bokeh(rnd(key, "b"), ["#f472b6", "#fbbf24", "#60a5fa", "#fb7185"], 18, 330, 512, 5, 12))
    themes["greathornbill"] = build(
        "linear-gradient(180deg,#14532d 0%,#16a34a 55%,#bef264 100%)",
        rays("#fef9c3", .2, 6, (330, -30)) + leaves(rnd(key, "l"), ["#052e16", "#166534", "#15803d", "#4d7c0f"], 16), glows=[])
    themes["pigeon"] = build(
        "linear-gradient(180deg,#c4b5fd 0%,#fbcfe8 55%,#fde68a 100%)",
        clouds(rnd(key, "c"), 5, "#fff", .8) + sun(110, 130, 36, "#fff7ed", "#fde68a"), glows=["#fde68a"])
    themes["rockhopper_penguin"] = build(
        "linear-gradient(180deg,#bae6fd 0%,#e0f2fe 55%,#ffffff 100%)",
        mountains("#93c5fd", 330, key, .55, True) + snow(rnd(key, "s"), 42) + ice_crystals(rnd(key, "i"), 6, "#38bdf8")
        + '<path d="M0 512 L0 430 Q256 400 512 430 L512 512Z" fill="#fff"/>', "rgba(30,64,175,.28)")
    themes["sacred_ibis"] = build(
        "linear-gradient(180deg,#fb923c 0%,#fcd34d 55%,#fef3c7 100%)",
        sun(256, 300, 64, "#fffbeb", "#fb923c") + waves("#0e7490", 410, .85, 2) + reeds("#365314", key), glows=["#fb923c"])
    themes["stellers_sea_eagle"] = build(
        "linear-gradient(180deg,#1e3a8a 0%,#6366f1 40%,#fdba74 100%)",
        mountains("#1e293b", 340, key, .95, True) + clouds(rnd(key, "c"), 3, "#fde68a", .5, 90, 220) + waves("#0f172a", 420, .9, 2))
    themes["turaco"] = build(
        "linear-gradient(180deg,#0f766e 0%,#14b8a6 55%,#a7f3d0 100%)",
        rays("#ecfeff", .18, 6, (180, -30)) + leaves(rnd(key, "l"), ["#064e3b", "#047857", "#0d9488", "#134e4a"], 15))
    themes["goldenpheasant"] = build(
        "linear-gradient(180deg,#7f1d1d 0%,#b91c1c 55%,#f59e0b 100%)",
        bokeh(rnd(key, "b"), ["#fde047", "#fbbf24", "#fb923c", "#fff7ed"], 28, 0, 512, 10, 34)
        + '<path d="M0 512 L0 450 Q256 420 512 450 L512 512Z" fill="#450a0a" opacity=".55"/>')

    # --- dinosaurios (pack dino)
    themes["trex"] = build(
        "linear-gradient(180deg,#7f1d1d 0%,#ea580c 55%,#fcd34d 100%)",
        sun(92, 96, 40, "#fff7ed", "#fb923c") + volcano(400, 270, 200, 170, "#fb923c", "#2a0f0f") + hills("#431407", 420, 22, key), glows=["#fb923c"])
    themes["spinosaurus"] = build(
        "linear-gradient(180deg,#065f46 0%,#10b981 55%,#d9f99d 100%)",
        rays("#ecfccb", .22, 6, (330, -30)) + waves("#047857", 400, .9, 2) + reeds("#064e3b", key))
    themes["triceratops"] = build(
        "linear-gradient(180deg,#38bdf8 0%,#86efac 70%,#4ade80 100%)",
        clouds(rnd(key, "c"), 3) + mountains("#15803d", 330, key, .85) + hills("#16a34a", 400, 22, key))
    themes["stegosaurus"] = build(
        "linear-gradient(180deg,#9a3412 0%,#f97316 50%,#fde68a 100%)",
        sun(380, 250, 58, "#fff7ed", "#fb923c") + leaves(rnd(key, "l"), ["#14532d", "#166534", "#365314"], 10) + hills("#365314", 430, 18, key), glows=["#fb923c"])
    themes["ankylosaurus"] = build(
        "linear-gradient(180deg,#fcd34d 0%,#fb923c 55%,#b45309 100%)",
        sun(380, 130, 46, "#fffbeb", "#fde68a") + dunes("#92400e", "#78350f", 380), glows=["#fde68a"])
    themes["carnotaurus"] = build(
        "linear-gradient(180deg,#450a0a 0%,#be123c 55%,#fb7185 100%)",
        moon(380, 110, 40, "#fecdd3", "#fb7185") + volcano(120, 300, 190, 160, "#f43f5e", "#1c0a0a") + hills("#1c0a0a", 430, 18, key), glows=["#fb7185", "#f43f5e"])
    themes["oviraptor"] = build(
        "linear-gradient(180deg,#fda4af 0%,#fde68a 55%,#fef3c7 100%)",
        sun(256, 340, 62, "#fffbeb", "#fb923c") + dunes("#fbbf24", "#f59e0b", 390) + clouds(rnd(key, "c"), 3, "#fff", .7), glows=["#fb923c"])
    themes["pachycephalosaurus"] = build(
        "linear-gradient(180deg,#0ea5e9 0%,#a5b4fc 55%,#e0e7ff 100%)",
        mountains("#64748b", 320, key, .8, True) + mountains("#334155", 380, key + "b", .95) + clouds(rnd(key, "c"), 3))
    themes["plesiosaurus"] = build(
        "linear-gradient(180deg,#0c4a6e 0%,#0284c7 45%,#22d3ee 100%)",
        rays("#e0f2fe", .22, 7, (256, -40)) + bubbles(rnd(key, "b"), 20) + waves("#075985", 420, .8, 2), "rgba(2,6,23,.35)")
    themes["pterodactylus"] = build(
        "linear-gradient(180deg,#4338ca 0%,#f472b6 50%,#fdba74 100%)",
        sun(256, 300, 56, "#fff7ed", "#fde68a") + clouds(rnd(key, "c"), 4, "#fbcfe8", .7, 60, 260) + volcano(110, 330, 170, 140, "#fb923c", "#1e1b4b") + volcano(410, 340, 150, 120, "#fb923c", "#1e1b4b"), glows=["#fde68a", "#fb923c"])

    # --- animales (pack animal010)
    themes["agentowl"] = build(
        "linear-gradient(180deg,#0f172a 0%,#312e81 55%,#6d28d9 100%)",
        stars(rnd(key, "s"), 50) + moon(100, 100, 34) + spotlight("#c4b5fd", .26, 256), glows=["#fde68a"])
    themes["asian_elephant"] = build(
        "linear-gradient(180deg,#f97316 0%,#fbbf24 55%,#fde68a 100%)",
        sun(256, 290, 70, "#fffbeb", "#fb923c") + acacia(110, 350) + dunes("#a16207", "#854d0e", 410), glows=["#fb923c"])
    themes["axolotl"] = build(
        "linear-gradient(180deg,#0e7490 0%,#2dd4bf 50%,#fbcfe8 100%)",
        rays("#ecfeff", .2, 6, (256, -40)) + bubbles(rnd(key, "b"), 24) + '<path d="M0 512 L0 460 Q128 430 256 456 T512 450 L512 512Z" fill="#134e4a" opacity=".55"/>', "rgba(4,47,46,.4)")
    themes["barn_owl"] = build(
        "linear-gradient(180deg,#020617 0%,#1e1b4b 55%,#4c1d95 100%)",
        stars(rnd(key, "s"), 50) + moon(390, 100, 46) + firs("#020617", 430, key, 1, 7), "rgba(0,0,0,.45)", glows=["#fde68a"])
    themes["black_wolf"] = build(
        "linear-gradient(180deg,#0b1020 0%,#1e3a8a 60%,#93c5fd 100%)",
        stars(rnd(key, "s"), 36, 250) + moon(256, 130, 66, "#f8fafc", "#bfdbfe") + mountains("#0f172a", 340, key, .95, True) + firs("#020617", 430, key, 1, 8) + snow(rnd(key, "n"), 36), "rgba(2,6,23,.4)", glows=["#bfdbfe"])
    themes["bunnykit"] = build(
        "linear-gradient(180deg,#fbcfe8 0%,#fef9c3 65%,#bbf7d0 100%)",
        clouds(rnd(key, "c"), 3, "#fff", .85) + hills("#86efac", 390, 22, key) + hills("#4ade80", 440, 16, key + "2")
        + bokeh(rnd(key, "b"), ["#f9a8d4", "#fde047", "#fff", "#c4b5fd"], 20, 330, 512, 5, 12))
    themes["chimpanzee"] = build(
        "linear-gradient(180deg,#14532d 0%,#65a30d 60%,#d9f99d 100%)",
        rays("#fef9c3", .2, 6, (140, -30)) + leaves(rnd(key, "l"), ["#052e16", "#14532d", "#3f6212", "#166534"], 16))
    themes["goldfish"] = build(
        "linear-gradient(180deg,#0369a1 0%,#38bdf8 55%,#fed7aa 100%)",
        rays("#fff", .2, 7, (256, -40)) + bubbles(rnd(key, "b"), 24) + '<path d="M0 512 L0 470 Q130 440 256 466 T512 455 L512 512Z" fill="#fdba74" opacity=".5"/>', "rgba(12,74,110,.35)")
    themes["ostrich"] = build(
        "linear-gradient(180deg,#38bdf8 0%,#fde68a 60%,#fbbf24 100%)",
        sun(390, 130, 50, "#fffbeb", "#fde68a") + clouds(rnd(key, "c"), 2) + dunes("#f59e0b", "#d97706", 390), glows=["#fde68a"])
    themes["sun_bear"] = build(
        "linear-gradient(180deg,#1b4332 0%,#52b788 55%,#fde68a 100%)",
        rays("#fef9c3", .22, 6, (300, -30)) + firs("#081c15", 440, key, .85, 6) + leaves(rnd(key, "l"), ["#081c15", "#1b4332", "#2d6a4f"], 10))

    # --- navidad (pack human025)
    xmas_red = ["#ef4444", "#fbbf24", "#22c55e", "#fff7ed"]
    themes["cocoa_stall_girl"] = build(
        "linear-gradient(180deg,#3b1d12 0%,#9a3412 55%,#fbbf24 100%)",
        bokeh(rnd(key, "b"), ["#fde68a", "#fbbf24", "#fb923c", "#fff7ed"], 26, 0, 360, 10, 34) + string_lights(["#fde047", "#f87171", "#4ade80", "#60a5fa"], 52, key) + steam("#fff"), "rgba(67,20,7,.5)")
    themes["fir_tree_seller"] = build(
        "linear-gradient(180deg,#052e16 0%,#14532d 55%,#1e3a8a 100%)",
        stars(rnd(key, "s"), 28, 220) + firs("#022c22", 410, key, .95, 8) + snow(rnd(key, "n"), 60) + '<path d="M0 512 L0 450 Q256 425 512 450 L512 512Z" fill="#e0f2fe"/>', "rgba(2,44,34,.4)")
    themes["gift_pile_dad"] = build(
        "linear-gradient(180deg,#7f1d1d 0%,#dc2626 50%,#166534 100%)",
        confetti(rnd(key, "c"), xmas_red, 50) + bokeh(rnd(key, "b"), ["#fde047", "#fff7ed", "#fbbf24"], 20, 0, 400, 8, 26), "rgba(69,10,10,.45)")
    themes["gingerbread_baker"] = build(
        "linear-gradient(180deg,#9a3412 0%,#f97316 50%,#fef3c7 100%)",
        bokeh(rnd(key, "b"), ["#fff7ed", "#fde68a", "#fecaca", "#fb923c"], 26, 0, 512, 10, 34) + confetti(rnd(key, "c"), ["#ef4444", "#fff", "#22c55e"], 26) + snow(rnd(key, "s"), 24), "rgba(124,45,18,.4)")
    themes["kettle_volunteer"] = build(
        "linear-gradient(180deg,#1e3a8a 0%,#6366f1 45%,#fbbf24 100%)",
        stars(rnd(key, "s"), 24, 200) + bokeh(rnd(key, "b"), ["#fde68a", "#fbbf24", "#fff7ed"], 24, 120, 512, 10, 32) + snow(rnd(key, "n"), 46), "rgba(30,27,75,.45)")
    themes["market_caroler"] = build(
        "linear-gradient(180deg,#0f172a 0%,#4c1d95 50%,#be185d 100%)",
        string_lights(["#fde047", "#f472b6", "#60a5fa", "#4ade80"], 48, key) + notes(rnd(key, "n"), "#fde68a", 8) + bokeh(rnd(key, "b"), ["#fbbf24", "#f472b6"], 16, 200, 512, 8, 26) + snow(rnd(key, "s"), 24), "rgba(15,23,42,.5)")
    themes["nutcracker_busker"] = build(
        "linear-gradient(180deg,#450a0a 0%,#991b1b 55%,#7f1d1d 100%)",
        spotlight("#fde68a", .3, 256) + bokeh(rnd(key, "b"), ["#fbbf24", "#fde68a"], 18, 0, 512, 8, 26) + notes(rnd(key, "n"), "#fde68a", 5), "rgba(69,10,10,.5)")
    themes["rink_skater"] = build(
        "linear-gradient(180deg,#a5f3fc 0%,#e0f2fe 50%,#f8fafc 100%)",
        ice_crystals(rnd(key, "i"), 10, "#0ea5e9") + snow(rnd(key, "s"), 34, "#fff") + rink_lines("#38bdf8"), "rgba(30,64,175,.28)")

    fallback = build("linear-gradient(135deg,#7c3aed,#2563eb 60%,#22d3ee)", stars(r, 30))
    return themes.get(key, fallback)


# --------------------------------------------------------------------------- render
HTML = """<!doctype html><html><head><meta charset="utf-8">
<script type="module" src="{mv}"></script>
<style>
html,body{{margin:0;width:{s}px;height:{s}px;overflow:hidden;background:#000}}
#p{{position:relative;width:{s}px;height:{s}px;background:{bg};overflow:hidden}}
#p svg.scene{{position:absolute;inset:0}}
#vig{{position:absolute;inset:0;background:radial-gradient(ellipse at 50% 55%,rgba(255,255,255,0) 45%,rgba(0,0,0,.34) 100%)}}
#ground{{position:absolute;left:96px;width:320px;top:416px;height:56px;border-radius:50%;
  background:radial-gradient(ellipse at center,{ground} 0%,rgba(0,0,0,0) 70%)}}
model-viewer{{position:absolute;left:0;top:0;width:{s}px;height:{s}px;background:transparent;transform-origin:0 0;
  --poster-color:transparent;--progress-bar-color:transparent}}
</style></head><body>
<div id="p">
<svg class="scene" width="{s}" height="{s}" viewBox="0 0 {s} {s}" xmlns="http://www.w3.org/2000/svg">
<defs>
<filter id="soft" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="6"/></filter>
<filter id="soft2" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="5"/></filter>
{defs}</defs>
{svg}
</svg>
<div id="vig"></div><div id="ground"></div>
<model-viewer id="mv" src="{src}" camera-orbit="24deg 80deg auto" field-of-view="28deg"
  exposure="1.15" shadow-intensity="0.85" shadow-softness="1" environment-image="neutral"
  interaction-prompt="none" disable-zoom></model-viewer>
</div></body></html>"""

JS_POSE = """async () => {
  const mv = document.getElementById('mv');
  if (!mv.loaded) await new Promise(r => mv.addEventListener('load', r, {once: true}));
  const names = mv.availableAnimations || [];
  const pick = names.find(n => /idle/i.test(n)) || names[0];
  if (pick) { mv.animationName = pick; mv.play(); await new Promise(r => setTimeout(r, 350)); mv.pause(); mv.currentTime = 0.6; }
  await new Promise(r => setTimeout(r, 700));
  return {names, pick};
}"""


JS_HIDE_SCENE = """() => {
  for (const sel of ['svg.scene', '#vig', '#ground']) document.querySelector(sel).style.visibility = 'hidden';
  document.getElementById('p').style.background = 'transparent';
  document.body.style.background = 'transparent';
  document.documentElement.style.background = 'transparent';
}"""

JS_SHOW_SCENE = """() => {
  for (const sel of ['svg.scene', '#vig', '#ground']) document.querySelector(sel).style.visibility = 'visible';
  document.getElementById('p').style.background = '';
  document.body.style.background = '';
  document.documentElement.style.background = '';
}"""

JS_PLACE = """([tx, ty, sc, gw]) => {
  const mv = document.getElementById('mv');
  mv.style.transform = `translate(${tx}px, ${ty}px) scale(${sc})`;
  const g = document.getElementById('ground');
  g.style.width = gw + 'px';
  g.style.left = (256 - gw / 2) + 'px';
}"""


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        super().end_headers()


def serve():
    handler = partial(Quiet, directory=str(EMOTES))
    srv = socketserver.ThreadingTCPServer(("127.0.0.1", 0), handler)
    srv.daemon_threads = True
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv


def main(keys: list[str]) -> int:
    all_keys = sorted(p.stem for p in EMOTES.glob("*.glb"))
    keys = keys or all_keys
    OUT.mkdir(parents=True, exist_ok=True)
    srv = serve()
    port = srv.server_address[1]
    ok = 0
    with sync_playwright() as pw:
        browser = pw.chromium.launch(
            channel="chrome",
            headless=True,
            args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"],
        )
        page = browser.new_page(viewport={"width": SIZE, "height": SIZE}, device_scale_factor=2)
        for key in keys:
            if key not in all_keys:
                print("SKIP (sin glb):", key)
                continue
            bg, defs, svg, ground = scene(key)
            html = HTML.format(mv=MODEL_VIEWER, s=SIZE, bg=bg, defs=defs, svg=svg, ground=ground, src=f"http://127.0.0.1:{port}/{key}.glb")
            def handler(route, request, body=html):
                route.fulfill(body=body, content_type="text/html")

            page.route(f"http://127.0.0.1:{port}/__poster.html", handler)
            page.goto(f"http://127.0.0.1:{port}/__poster.html", wait_until="domcontentloaded", timeout=60000)
            try:
                info = page.evaluate(JS_POSE)
            except Exception as exc:  # noqa: BLE001
                print("FALLO", key, exc)
                page.unroute(f"http://127.0.0.1:{port}/__poster.html")
                continue
            # Pase 1: solo la figura (transparente) para medir su caja y encuadrarla igual en todos los emotes.
            page.evaluate(JS_HIDE_SCENE)
            alpha = Image.open(io.BytesIO(page.screenshot(type="png", omit_background=True))).convert("RGBA").split()[3]
            box = alpha.point(lambda v: 255 if v > 24 else 0).getbbox()
            if box:
                L, T, R, B = [v / 2 for v in box]
                w, h = R - L, B - T
                sc = min(1.55, 372 / max(h, 1), 400 / max(w, 1))
                cx = (L + R) / 2
                tx = SIZE / 2 - cx * sc
                ty = 436 - B * sc
                gw = max(150, min(360, w * sc * 1.05))
                page.evaluate(JS_PLACE, [tx, ty, sc, gw])
            page.evaluate(JS_SHOW_SCENE)
            page.wait_for_timeout(250)
            png = page.screenshot(type="png")
            # Pase 3: escena sin figura (fondo del visor 3D en vivo).
            page.evaluate("() => { document.getElementById('mv').style.visibility = 'hidden'; }")
            page.wait_for_timeout(120)
            bg_png = page.screenshot(type="png")
            page.unroute(f"http://127.0.0.1:{port}/__poster.html")
            Image.open(io.BytesIO(bg_png)).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS).save(
                OUT / f"{key}.bg.webp", "WEBP", quality=80, method=6
            )
            img = Image.open(io.BytesIO(png)).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
            dest = OUT / f"{key}.webp"
            img.save(dest, "WEBP", quality=84, method=6)
            print(f"OK {key:22s} {dest.stat().st_size // 1024:3d} KB  anim={info.get('pick')}")
            ok += 1
        browser.close()
    srv.shutdown()
    print(f"Listo: {ok}/{len(keys)}")
    return 0 if ok == len(keys) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
