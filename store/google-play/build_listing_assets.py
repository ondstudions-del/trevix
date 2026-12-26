"""
Genera assets de ficha Google Play para TREVIX:
  - icon-512.png
  - feature-graphic-1024x500.png
  - phone/01…08.png (1080×1920) ES + EN en captions bilingües cortos

Uso:
  python store/google-play/build_listing_assets.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "graphics"
PHONE = OUT / "phone"
ICON_SRC = ROOT / "mobile" / "assets" / "icon" / "icon_original.png"
MARK_SRC = ROOT / "mobile" / "assets" / "pet_game" / "battle_dragons_mark.jpg"
FONT_DISPLAY = ROOT / "Video" / "pro_assets" / "SpaceGrotesk-Bold.otf"
ASSETS = Path(r"C:\Users\USER\.cursor\projects\c-Users-USER-Desktop-trevix-2-0\assets")

# Zinc + marca TREVIX
BG = (9, 9, 11)
PURPLE = (124, 58, 237)
MID = (139, 92, 246)
BLUE = (37, 99, 235)
CYAN = (34, 211, 238)
TEXT = (250, 250, 250)
MUTED = (161, 161, 170)

# Orden Play: Feed → Reels → Chats → Live → Comunidades → Perfil → Dragons → Explorar
SHOTS = [
    (
        "4929436456883785092_121-7620d27e-831b-4e64-8fcd-4ab280be2667.jpg",
        "FEED",
        "Tu mundo, al instante",
        "Your world, instantly",
    ),
    (
        "4929436456883785088_121-44781646-b583-435d-b960-5edcfd21a364.jpg",
        "REELS",
        "Crea. Interactúa. Viraliza.",
        "Create. Engage. Go viral.",
    ),
    (
        "4929436456883785086_121-82a63d60-e29a-4df0-9e29-20f9005438c2.jpg",
        "CHATS",
        "Estilo y personalidad",
        "Style and personality",
    ),
    (
        "4929436456883785087_121-c7a41711-3dd3-4ef9-b9a5-cb95163f11db.jpg",
        "EN VIVO",
        "Lo que importa, ahora",
        "What matters, live",
    ),
    (
        "4929436456883785084_121-7dd29ef0-8655-42d8-9446-7715f9e3dec7.jpg",
        "COMUNIDADES",
        "Encuentra tu gente",
        "Find your people",
    ),
    (
        "4929436456883785091_121-110be909-0b6d-45e8-8133-67e0f056736f.jpg",
        "PERFIL",
        "Destaca como creador",
        "Stand out as a creator",
    ),
    (
        None,  # compuesto con mark del juego
        "THE BATTLE DRAGONS",
        "Mascota + minijuego",
        "Pet + minigame",
    ),
    (
        "4929436456883785085_121-71aadee3-ae75-4a70-b7aa-993d1c3fc4ea.jpg",
        "EXPLORA",
        "Música · comunidades · eventos",
        "Music · communities · events",
    ),
]


def font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    if path.is_file():
        return ImageFont.truetype(str(path), size)
    for fallback in (
        Path(r"C:\Windows\Fonts\bahnschrift.ttf"),
        Path(r"C:\Windows\Fonts\arialbd.ttf"),
        Path(r"C:\Windows\Fonts\arial.ttf"),
    ):
        if fallback.is_file():
            return ImageFont.truetype(str(fallback), size)
    return ImageFont.load_default()


def body_font(size: int) -> ImageFont.FreeTypeFont:
    for p in (
        Path(r"C:\Windows\Fonts\bahnschrift.ttf"),
        Path(r"C:\Windows\Fonts\segoeui.ttf"),
        Path(r"C:\Windows\Fonts\arial.ttf"),
    ):
        if p.is_file():
            return ImageFont.truetype(str(p), size)
    return font(FONT_DISPLAY, size)


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return m


def brand_bg(w: int, h: int) -> Image.Image:
    """Fondo zinc con glow violeta→azul."""
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = w * 0.55, h * 0.35
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (max(w, h) * 0.75)
    dist = np.clip(dist, 0, 1)
    t = (1 - dist) ** 2
    r = (9 + (124 - 9) * t).astype(np.uint8)
    g = (9 + (58 - 9) * t * 0.9).astype(np.uint8)
    b = (11 + (237 - 11) * t * 0.55 + (37 - 11) * (1 - dist) * 0.35).astype(np.uint8)
    arr = np.dstack([r, g, b])
    # Segundo glow cian abajo-izquierda
    cx2, cy2 = w * 0.2, h * 0.85
    dist2 = np.sqrt((xx - cx2) ** 2 + (yy - cy2) ** 2) / (max(w, h) * 0.55)
    dist2 = np.clip(dist2, 0, 1)
    t2 = (1 - dist2) ** 2.4 * 0.35
    arr = arr.astype(np.float32)
    arr[:, :, 0] += (34 - arr[:, :, 0]) * t2 * 0.2
    arr[:, :, 1] += (211 - arr[:, :, 1]) * t2 * 0.35
    arr[:, :, 2] += (238 - arr[:, :, 2]) * t2 * 0.45
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def cover_fit(img: Image.Image, box: tuple[int, int]) -> Image.Image:
    bw, bh = box
    iw, ih = img.size
    scale = max(bw / iw, bh / ih)
    nw, nh = int(iw * scale), int(ih * scale)
    img = img.resize((nw, nh), Image.Resampling.LANCZOS)
    left = (nw - bw) // 2
    top = (nh - bh) // 2
    return img.crop((left, top, left + bw, top + bh))


def make_icon() -> None:
    src = Image.open(ICON_SRC).convert("RGBA")
    out = src.resize((512, 512), Image.Resampling.LANCZOS)
    out.save(OUT / "icon-512.png", "PNG")
    print("OK icon-512.png")


def make_feature() -> None:
    w, h = 1024, 500
    base = brand_bg(w, h)
    # Soft vignette
    vignette = Image.new("L", (w, h), 0)
    vd = ImageDraw.Draw(vignette)
    for i in range(40):
        a = int(18 * (i / 40))
        vd.rectangle((i, i, w - 1 - i, h - 1 - i), outline=a)
    base = Image.composite(Image.new("RGB", (w, h), BG), base, vignette.filter(ImageFilter.GaussianBlur(8)))

    draw = ImageDraw.Draw(base)
    # Logo tile
    logo = Image.open(ICON_SRC).convert("RGBA").resize((148, 148), Image.Resampling.LANCZOS)
    mask = rounded_mask((148, 148), 36)
    logo.putalpha(mask)
    lx, ly = 72, (h - 148) // 2
    # shadow
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((lx + 6, ly + 10, lx + 148 + 6, ly + 148 + 10), radius=36, fill=(124, 58, 237, 90))
    shadow = shadow.filter(ImageFilter.GaussianBlur(18))
    base = Image.alpha_composite(base.convert("RGBA"), shadow)
    base.paste(logo, (lx, ly), logo)

    draw = ImageDraw.Draw(base)
    title = font(FONT_DISPLAY, 92)
    lema = body_font(28)
    draw.text((260, 155), "TREVIX", font=title, fill=TEXT)
    draw.text((262, 270), "Conecta. Comparte. Descubre.", font=lema, fill=MUTED)
    # Accent bar
    for i, col in enumerate([(MID), (PURPLE), (BLUE), (CYAN)]):
        draw.rounded_rectangle((260 + i * 58, 330, 260 + i * 58 + 48, 338), radius=4, fill=col)

    base.convert("RGB").save(OUT / "feature-graphic-1024x500.png", "PNG")
    print("OK feature-graphic-1024x500.png")


def phone_frame(screenshot: Image.Image, label: str, sub_es: str, sub_en: str) -> Image.Image:
    W, H = 1080, 1920
    canvas = brand_bg(W, H).convert("RGBA")

    # Caption header
    draw = ImageDraw.Draw(canvas)
    f_label = font(FONT_DISPLAY, 56)
    f_sub = body_font(30)
    # Measure
    lb = draw.textbbox((0, 0), label, font=f_label)
    lw = lb[2] - lb[0]
    draw.text(((W - lw) // 2, 72), label, font=f_label, fill=TEXT)
    sub = f"{sub_es}  ·  {sub_en}"
    sb = draw.textbbox((0, 0), sub, font=f_sub)
    sw = sb[2] - sb[0]
    # Truncate if too wide
    if sw > W - 80:
        sub = sub_es
        sb = draw.textbbox((0, 0), sub, font=f_sub)
        sw = sb[2] - sb[0]
    draw.text(((W - sw) // 2, 148), sub, font=f_sub, fill=MUTED)

    # Phone bezel
    frame_w, frame_h = 820, 1580
    fx = (W - frame_w) // 2
    fy = 220
    radius = 64
    # Outer glow
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rounded_rectangle((fx - 8, fy - 4, fx + frame_w + 8, fy + frame_h + 12), radius=radius + 8, fill=(124, 58, 237, 70))
    canvas = Image.alpha_composite(canvas, glow.filter(ImageFilter.GaussianBlur(22)))

    bezel = Image.new("RGBA", (frame_w, frame_h), (24, 24, 28, 255))
    bezel_mask = rounded_mask((frame_w, frame_h), radius)
    bezel.putalpha(bezel_mask)

    # Screen inset
    pad = 18
    sw, sh = frame_w - pad * 2, frame_h - pad * 2
    screen = cover_fit(screenshot.convert("RGB"), (sw, sh)).convert("RGBA")
    sm = rounded_mask((sw, sh), radius - 12)
    screen.putalpha(sm)
    bezel.paste(screen, (pad, pad), screen)

    # Notch hint
    nd = ImageDraw.Draw(bezel)
    nd.rounded_rectangle((frame_w // 2 - 70, 28, frame_w // 2 + 70, 46), radius=10, fill=(9, 9, 11, 200))

    canvas.paste(bezel, (fx, fy), bezel)

    # Footer brand
    draw = ImageDraw.Draw(canvas)
    foot = body_font(26)
    t = "TREVIX"
    tb = draw.textbbox((0, 0), t, font=foot)
    draw.text(((W - (tb[2] - tb[0])) // 2, H - 78), t, font=foot, fill=MUTED)

    return canvas.convert("RGB")


def dragons_shot() -> Image.Image:
    """Slide compuesto para mascota / THE BATTLE DRAGONS."""
    w, h = 900, 1600
    img = brand_bg(w, h).convert("RGBA")
    draw = ImageDraw.Draw(img)
    raw = np.asarray(Image.open(MARK_SRC).convert("RGB"), dtype=np.int16)
    # El emblema se exportó con damero gris/blanco incrustado: sustituir por zinc.
    mx_c = np.maximum(np.maximum(raw[:, :, 0], raw[:, :, 1]), raw[:, :, 2])
    mn_c = np.minimum(np.minimum(raw[:, :, 0], raw[:, :, 1]), raw[:, :, 2])
    chroma = mx_c - mn_c
    lum = (raw[:, :, 0] + raw[:, :, 1] + raw[:, :, 2]) // 3
    checker = (chroma < 28) & (lum > 150)
    cleaned = raw.copy()
    cleaned[checker] = (15, 15, 20)
    mark = Image.fromarray(cleaned.astype(np.uint8))
    size = 520
    mark = cover_fit(mark, (size, size)).convert("RGBA")
    disc = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    dd = ImageDraw.Draw(disc)
    dd.ellipse((0, 0, size - 1, size - 1), fill=(15, 15, 20, 255))
    circ = Image.new("L", (size, size), 0)
    ImageDraw.Draw(circ).ellipse((0, 0, size - 1, size - 1), fill=255)
    mark.putalpha(circ)
    disc.paste(mark, (0, 0), mark)
    mx, my = (w - size) // 2, 380
    ring = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.ellipse((mx - 16, my - 16, mx + size + 16, my + size + 16), outline=(*PURPLE, 220), width=8)
    rd.ellipse((mx - 28, my - 28, mx + size + 28, my + size + 28), outline=(*CYAN, 90), width=4)
    img = Image.alpha_composite(img, ring)
    img.paste(disc, (mx, my), disc)

    title = font(FONT_DISPLAY, 54)
    sub = body_font(32)
    for i, line in enumerate(["THE BATTLE", "DRAGONS"]):
        bb = draw.textbbox((0, 0), line, font=title)
        tw = bb[2] - bb[0]
        draw.text(((w - tw) // 2, 980 + i * 64), line, font=title, fill=TEXT)
    s = "Cuida tu dragón · juega y vuela"
    sb = draw.textbbox((0, 0), s, font=sub)
    draw.text(((w - (sb[2] - sb[0])) // 2, 1140), s, font=sub, fill=MUTED)
    return img.convert("RGB")


def make_phones() -> None:
    PHONE.mkdir(parents=True, exist_ok=True)
    for i, (fname, label, es, en) in enumerate(SHOTS, start=1):
        if fname is None:
            shot = dragons_shot()
        else:
            path = ASSETS / fname
            if not path.is_file():
                # fallback: frames ya copiados en Video/_build_promo
                alt = ROOT / "Video" / "_build_promo" / path.name.replace(".jpg", ".png")
                if alt.is_file():
                    path = alt
                else:
                    raise FileNotFoundError(f"Falta frame: {fname}")
            shot = Image.open(path)
        out = phone_frame(shot, label, es, en)
        dest = PHONE / f"{i:02d}.png"
        out.save(dest, "PNG", optimize=True)
        print(f"OK phone/{dest.name} ({label})")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    PHONE.mkdir(parents=True, exist_ok=True)
    if not ICON_SRC.is_file():
        raise SystemExit(f"Falta icono: {ICON_SRC}")
    make_icon()
    make_feature()
    make_phones()
    print(f"Listo → {OUT}")


if __name__ == "__main__":
    main()
