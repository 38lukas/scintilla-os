#!/usr/bin/env python3
# Scintilla OS: gibt allen Icons in assets/icons/apps exakt dieselbe Kachel.
# Löst das farbige Symbol aus dem Bild (z. B. einem orangen Gemini-Entwurf), färbt es auf den Akzent um und setzt es
# auf eine neu gezeichnete Kachel, wie bei den Scintilla-Apps (tools/make-icons.py). Schatten und Hintergrund des Entwurfs fallen weg.
# Aufruf: python3 -I tools/unify-app-icons.py [ordner]   (überschreibt die PNGs; mehrfach ausführbar)
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE, SS = 512, 4                                    # Ausgabegröße, Überabtastung für glatte Kanten
TILE, RIM, BASE = (30, 28, 27), (51, 48, 45), (18, 17, 16)  # SURFACE, OVERLAY, BASE aus steps/07-theme.sh
ACCENT = (226, 121, 78)                                    # ACCENT aus steps/07-theme.sh
# Kachel wie in make-icons.py (128er Raster: x 6, Breite 116, Radius 28, Rand 2), auf 512 hochgerechnet.
X0, W, R, STROKE = 24, 464, 112, 8
# Außenkante der Kachel samt Rand: darauf wird die Außenkante des Entwurfs abgebildet (so bleibt ein zweiter Lauf gleich).
OUT0, OUTW = X0 - STROKE // 2, W + STROKE


def tile():
    big = Image.new('RGBA', (SIZE * SS,) * 2, (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    o, s = (X0 - STROKE / 2) * SS, (X0 + W + STROKE / 2) * SS
    d.rounded_rectangle((o, o, s, s), radius=(R + STROKE / 2) * SS, fill=RIM)
    o, s = (X0 + STROKE / 2) * SS, (X0 + W - STROKE / 2) * SS
    d.rounded_rectangle((o, o, s, s), radius=(R - STROKE / 2) * SS, fill=TILE)
    return big.resize((SIZE, SIZE), Image.LANCZOS)


def luma(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def recolor(c):
    # Symbol -> Akzent, Schattierung bleibt: dunklere Töne abdunkeln, Glanzlichter Richtung Weiß aufhellen.
    # Bezug ist die Helligkeit des Akzents, damit ein schon umgefärbtes Symbol beim nächsten Lauf nicht heller wird.
    f = luma(c) / luma(ACCENT)
    if f <= 1:
        return [round(v * f) for v in ACCENT]
    w = min(1.0, (luma(c) - luma(ACCENT)) / (255 - luma(ACCENT)))
    return [round(v + (255 - v) * w) for v in ACCENT]


def symbol(im):
    # Kachel des Entwurfs finden und auf die neue Kachel skalieren, damit das Symbol gleich groß bleibt.
    box = im.getchannel('A').point(lambda a: 255 if a > 128 else 0).getbbox()
    im = im.crop(box).resize((OUTW, OUTW), Image.LANCZOS)
    out = Image.new('RGBA', (OUTW, OUTW), (0, 0, 0, 0))
    src, dst = im.load(), out.load()
    for y in range(OUTW):
        for x in range(OUTW):
            r, g, b, a = src[x, y]
            # Das Symbol erkennt man am Abstand Rot zu Blau (Kachel und Schatten: unter 20). Oranger Entwurf: Rot
            # über 100 vor Blau; blaues Symbol (älterer Stand): Blau über 60 vor Rot.
            t = max(0.0, min(1.0, (r - b - 12) / 95) if r > b else min(1.0, (b - r - 20) / 40)) * a / 255
            if t <= 0:
                continue
            # Kantenpixel sind mit dem Hintergrund gemischt: Farbe des reinen Symbols zurückrechnen.
            c = [max(0, min(255, round((v - (1 - t) * k) / t))) for v, k in zip((r, g, b), TILE)]
            dst[x, y] = (*recolor(c), round(t * 255))
    return out


def unify(path):
    sym = symbol(Image.open(path).convert('RGBA'))
    # Einheitlicher, weicher Schatten unter dem Symbol.
    alpha = sym.getchannel('A').point(lambda a: a * 0.7)
    shadow = Image.new('RGBA', sym.size, (*BASE, 0))
    shadow.putalpha(alpha.filter(ImageFilter.GaussianBlur(6)))
    out = tile()
    out.alpha_composite(shadow, (OUT0, OUT0 + 6))
    out.alpha_composite(sym, (OUT0, OUT0))
    # Nichts außerhalb der Kachel: Schatten am Rand abschneiden.
    out.putalpha(ImageChops.multiply(out.getchannel('A'), tile().getchannel('A')))
    out.save(path, optimize=True)


for p in sorted(Path(sys.argv[1] if len(sys.argv) > 1 else 'assets/icons/apps').glob('*.png')):
    unify(p)
    print(f'unified {p}')
