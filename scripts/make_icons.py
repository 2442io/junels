#!/usr/bin/env python3
"""App-Icon aus der Junels-Figur (Kissen mit Augen, Haken und schwebendem Punkt) erzeugen.

Einmal lokal ausführen (braucht Pillow); die PNGs liegen danach in scripts/icons/ und werden von
patch_platforms.py in die Plattform-Projekte kopiert:  python3 scripts/make_icons.py
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent / "icons"
BG, BG2, MINT, EYE = (0x56, 0x5D, 0x6C), (0x64, 0x6C, 0x7C), (0xB4, 0xD9, 0xC9), (0x16, 0x26, 0x1F)
S = 2048  # groß zeichnen, dann verkleinern


def figure(d: ImageDraw.ImageDraw, ox: float, oy: float, k: float):
    """Figur zeichnen; gezeichnet auf 60 × 60, k = Pixel je Einheit."""
    def p(x, y):
        return (ox + x * k, oy + y * k)
    # Haken links unten (Quadratische Kurve 9,51 → 5,44 über 4,50), runde Enden
    for i in range(41):
        t = i / 40
        x = (1 - t) ** 2 * 9 + 2 * (1 - t) * t * 4 + t * t * 5
        y = (1 - t) ** 2 * 51 + 2 * (1 - t) * t * 50 + t * t * 44
        cx, cy = p(x, y)
        d.ellipse((cx - 3 * k, cy - 3 * k, cx + 3 * k, cy + 3 * k), fill=MINT)
    d.rounded_rectangle((*p(9, 19), *p(51, 55)), radius=15 * k, fill=MINT)
    for x in (22.5, 37.5):
        cx, cy = p(x, 36)
        d.ellipse((cx - 3.2 * k, cy - 5 * k, cx + 3.2 * k, cy + 5 * k), fill=EYE)
    cx, cy = p(42, 8)
    d.ellipse((cx - 4.5 * k, cy - 4.5 * k, cx + 4.5 * k, cy + 4.5 * k), fill=MINT)


def tile(inset: float, radius: float, fig: float) -> Image.Image:
    """Icon: Fläche mit Rand `inset` (Anteil), Eckenradius und Figurgröße (Anteil der Fläche)."""
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    a, b = S * inset, S * (1 - inset)
    grad = Image.new("RGBA", (S, S))
    gd = ImageDraw.Draw(grad)
    for y in range(S):
        t = y / S
        gd.line((0, y, S, y), fill=tuple(round(BG2[i] + (BG[i] - BG2[i]) * t) for i in range(3)) + (255,))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((a, a, b, b), radius=(b - a) * radius, fill=255)
    im.paste(grad, (0, 0), mask)
    side = (b - a) * fig
    k = side / 60
    # Figur optisch mittig (ihr Schwerpunkt liegt etwas unter der Mitte des 60er-Felds)
    figure(ImageDraw.Draw(im), S / 2 - 30 * k + 1.5 * k, S / 2 - 30 * k - 1.5 * k, k)
    return im


def save(im: Image.Image, path: Path, size: int):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.resize((size, size), Image.LANCZOS).save(path)


if __name__ == "__main__":
    full = tile(0.0, 0.0, 0.60)        # Android: volle Fläche, das System schneidet die Form
    mac = tile(0.098, 0.2237, 0.66)    # macOS: abgerundetes Quadrat mit Rand
    for name, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        save(full, ROOT / f"android/mipmap-{name}/ic_launcher.png", px)
    for px in (16, 32, 64, 128, 256, 512, 1024):
        save(mac, ROOT / f"macos/app_icon_{px}.png", px)
    save(full, ROOT / "junels_1024.png", 1024)
    save(mac, ROOT / "junels_mac_512.png", 512)
    print("Icons geschrieben nach", ROOT)
