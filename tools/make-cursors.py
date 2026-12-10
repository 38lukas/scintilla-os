#!/usr/bin/env python3
"""Erzeugt das Mauszeiger-Theme "Scintilla" nach assets/cursors/Scintilla.

Dunkle Zeiger mit eisblauem Rand, passend zur Palette in steps/07-theme.sh.
Läuft nur beim Entwickeln (braucht numpy, für die Vorschau auch Pillow); das Ergebnis
liegt im Repo, install.sh kopiert es nur. Aufruf: python3 tools/make-cursors.py [vorschau.png]
"""
import math
import os
import shutil
import struct
import sys

import numpy as np

# ── Einstellungen ────────────────────────────────────────────────────────────

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'cursors', 'Scintilla')
FILL = (0x13, 0x16, 0x1B)    # BG
EDGE = (0x7A, 0xA2, 0xD6)    # ACCENT
SIZES = (24, 32, 48, 64)      # Pixelgrößen; GNOME wählt je nach Bildschirm-Skalierung
UNIT = 32                    # Alle Formen sind auf einer Fläche von 32 x 32 Einheiten gezeichnet
BORDER = 1.5                 # Randbreite in Einheiten
SS = 4                       # Kantenglättung: 4 x 4 Proben pro Pixel

# ── Hilfsfunktionen: Formen als Abstandsfelder ───────────────────────────────
# Jede Form liefert pro Punkt den Abstand zur Kante (negativ = innen). So entsteht der Rand
# einfach als "Abstand kleiner als BORDER", in jeder Größe gleich sauber.

def seg(px, py, a, b):
    ax, ay, bx, by = *a, *b
    dx, dy = bx - ax, by - ay
    t = np.clip(((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(px - ax - t * dx, py - ay - t * dy)

def capsule(a, b, r):
    return lambda px, py: seg(px, py, a, b) - r

def circle(c, r):
    return lambda px, py: np.hypot(px - c[0], py - c[1]) - r

def ring(c, r, w):
    return lambda px, py: np.abs(np.hypot(px - c[0], py - c[1]) - r) - w

def poly(pts, r=0.0):
    def f(px, py):
        d = np.full(px.shape, 1e9)
        inside = np.zeros(px.shape, bool)
        for (ax, ay), (bx, by) in zip(pts, pts[1:] + pts[:1]):
            d = np.minimum(d, seg(px, py, (ax, ay), (bx, by)))
            cross = ((ay > py) != (by > py)) & (px < (bx - ax) * (py - ay) / (by - ay + 1e-12) + ax)
            inside ^= cross
        return np.where(inside, -d, d) - r
    return f

def union(*shapes):
    return lambda px, py: np.minimum.reduce([s(px, py) for s in shapes])

def rot(shape, deg, c=(16, 16)):
    """Dreht eine Form um den Punkt c."""
    co, si = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    def f(px, py):
        x, y = px - c[0], py - c[1]
        return shape(c[0] + x * co + y * si, c[1] - x * si + y * co)
    return f

def render(layers, size):
    """Malt Ebenen (Form, Füllfarbe, Randfarbe oder None) als RGBA-Bild, Alpha vormultipliziert."""
    n = size * SS
    c = (np.arange(n) + 0.5) * UNIT / n
    px, py = np.meshgrid(c, c)
    rgb = np.zeros((n, n, 3))
    a = np.zeros((n, n))
    for shape, fill, edge in layers:
        d = shape(px, py)
        if edge is not None:
            m = d <= BORDER
            rgb[m], a[m] = edge, 1
        m = d <= 0
        rgb[m], a[m] = fill, 1
    rgb = (rgb * a[..., None]).reshape(size, SS, size, SS, 3).mean((1, 3))
    a = a.reshape(size, SS, size, SS).mean((1, 3))
    return np.dstack([rgb, a * 255]).round().astype(np.uint8)

# ── Formen ───────────────────────────────────────────────────────────────────

ARROW = poly([(5, 3.5), (5, 21.5), (9.6, 17.6), (12.6, 24.4), (15.8, 23), (12.9, 16.4), (19, 16.4)], 0.6)

def double_arrow(l=11.0, h=4.6):
    """Waagerechter Doppelpfeil um die Mitte."""
    return union(capsule((16 - l + 4, 16), (16 + l - 4, 16), 0.9),
                 poly([(16 - l, 16), (16 - l + h, 16 - h), (16 - l + h, 16 + h)], 0.5),
                 poly([(16 + l, 16), (16 + l - h, 16 - h), (16 + l - h, 16 + h)], 0.5))

PALM = poly([(10.5, 16), (22.5, 16), (22.5, 22), (20, 26.5), (13.5, 26.5), (10.5, 22)], 1.6)
POINTER = union(PALM, capsule((12.6, 6.5), (12.6, 18), 2.1), capsule((16.6, 14.6), (16.6, 18), 2.0),
                capsule((20.4, 15.4), (20.4, 18), 2.0), capsule((7.6, 17.4), (10.6, 21.5), 2.0))
GRAB = union(PALM, capsule((12.4, 9), (12.4, 18), 1.9), capsule((16.4, 7.4), (16.4, 18), 1.9),
             capsule((20.4, 9), (20.4, 18), 1.9), capsule((24, 12.5), (23, 19), 1.7),
             capsule((7, 16.4), (10.6, 21.5), 1.9))
GRABBING = union(PALM, capsule((12.4, 14.4), (12.4, 18), 1.9), capsule((16.4, 13.6), (16.4, 18), 1.9),
                 capsule((20.4, 14.4), (20.4, 18), 1.9), capsule((9, 18), (10.8, 21), 1.9))
TEXT = union(capsule((16, 6), (16, 26), 0.8), capsule((13, 5.2), (19, 5.2), 0.8), capsule((13, 26.8), (19, 26.8), 0.8))
CROSS = union(capsule((16, 5), (16, 27), 0.7), capsule((5, 16), (27, 16), 0.7))
MOVE = union(double_arrow(12, 4), rot(double_arrow(12, 4), 90))
FORBIDDEN = union(ring((16, 16), 8.6, 1.5), capsule((10.2, 10.2), (21.8, 21.8), 1.3))

def spinner(c, r, dot, frame, frames=8):
    """Punktekreis; der Punkt `frame` und sein Nachläufer sind im Akzent gefüllt. Ergibt die Ebenen eines Bildes."""
    pos = [(c[0] + r * math.sin(2 * math.pi * i / frames), c[1] - r * math.cos(2 * math.pi * i / frames)) for i in range(frames)]
    hot = {frame % frames, (frame - 1) % frames}
    return [(union(*[circle(p, dot) for p in pos]), FILL, EDGE),
            (union(*[circle(pos[i], dot + (0.5 if i == frame % frames else 0)) for i in hot]), EDGE, None)]

def one(shape):
    return [[(shape, FILL, EDGE)]]

# Name -> (Bilder, Hotspot in Einheiten, weitere Namen). Mehrere Bilder = Animation.
# Die weiteren Namen sind die alten X11-Namen, nach denen manche Programme noch fragen.
CURSORS = {
    'default': (one(ARROW), (4, 2.5), ['left_ptr', 'arrow', 'top_left_arrow']),
    'pointer': (one(POINTER), (12.6, 4), ['hand1', 'hand2', 'pointing_hand', 'e29285e634086352946a0e7090d73106',
                                         '9d800788f1b08800ae810202380a0822']),
    'text': (one(TEXT), (16, 16), ['xterm', 'ibeam']),
    'crosshair': (one(CROSS), (16, 16), ['cross', 'tcross', 'cell', 'plus']),
    'ew-resize': (one(double_arrow()), (16, 16), ['size_hor', 'e-resize', 'w-resize', 'col-resize', 'sb_h_double_arrow',
                                                'h_double_arrow', 'left_side', 'right_side', 'split_h',
                                                '028006030e0e7ebffc7f7070c0600140']),
    'ns-resize': (one(rot(double_arrow(), 90)), (16, 16), ['size_ver', 'n-resize', 's-resize', 'row-resize',
                                                         'sb_v_double_arrow', 'v_double_arrow', 'top_side', 'bottom_side',
                                                         'split_v', '00008160000006810000408080010102']),
    'nwse-resize': (one(rot(double_arrow(), 45)), (16, 16), ['size_fdiag', 'nw-resize', 'se-resize', 'top_left_corner',
                                                           'bottom_right_corner', 'bd_double_arrow',
                                                           'c7088f0f3e6c8088236ef8e1e3e70000']),
    'nesw-resize': (one(rot(double_arrow(), -45)), (16, 16), ['size_bdiag', 'ne-resize', 'sw-resize', 'top_right_corner',
                                                            'bottom_left_corner', 'fd_double_arrow',
                                                            'fcf1c3c7cd4491d801f1e1c78f100000']),
    'all-scroll': (one(MOVE), (16, 16), ['move', 'fleur', 'size_all', '4498f0e0c1937ffe01fd06f973665830',
                                        '9081237383d90e509aa00f00170e968f']),
    'not-allowed': (one(FORBIDDEN), (16, 16), ['forbidden', 'no-drop', 'dnd-no-drop', 'crossed_circle', 'circle',
                                              '03b6e0fcb3499374a867c041f52298f0']),
    'grab': (one(GRAB), (16, 16), ['openhand', 'hand', '5aca4d189052212118709018842178c0']),
    'grabbing': (one(GRABBING), (16, 16), ['closedhand', 'dnd-move', 'dnd-none', '208530c400c041818281048008011002']),
    'wait': ([spinner((16, 16), 8.5, 1.5, f) for f in range(8)], (16, 16), ['watch', 'clock']),
    'progress': ([[(ARROW, FILL, EDGE)] + spinner((23.5, 23.5), 5.2, 0.5, f) for f in range(8)], (4, 2.5),
                 ['left_ptr_watch', 'half-busy', '3ecb610c1bf2410f44200f48c40d3599',
                  '08e8e1c95fe2fc01f976f1e063a24ccd', '00000000000000020006000e7e9ffc3f']),
}
DELAY = 90  # Millisekunden pro Bild bei Animationen

# ── Schritt 1: Xcursor-Datei schreiben ───────────────────────────────────────

def xcursor(frames, hot):
    """Baut eine Xcursor-Datei: Kopf, Inhaltsverzeichnis, dann je Größe und Bild ein ARGB-Block."""
    images = []
    for size in SIZES:
        for layers in frames:
            img = render(layers, size).astype(np.uint32)
            argb = (img[..., 3] << 24) | (img[..., 0] << 16) | (img[..., 1] << 8) | img[..., 2]
            head = struct.pack('<9I', 36, 0xFFFD0002, size, 1, size, size,
                               round(hot[0] * size / UNIT), round(hot[1] * size / UNIT), DELAY if len(frames) > 1 else 0)
            images.append((size, head + argb.astype('<u4').tobytes()))
    out = b'Xcur' + struct.pack('<3I', 16, 0x10000, len(images))
    pos = 16 + 12 * len(images)
    for size, data in images:
        out += struct.pack('<3I', 0xFFFD0002, size, pos)
        pos += len(data)
    return out + b''.join(d for _, d in images)

# ── Schritt 2: Vorschau ──────────────────────────────────────────────────────

def preview(path):
    from PIL import Image
    cell, names = 96, list(CURSORS)
    sheet = Image.new('RGB', (cell * 7, cell * 2 * 2), FILL)
    for bg_i, bg in enumerate([(0x2B, 0x31, 0x3A), (0xF2, 0xF5, 0xF9)]):
        for i, name in enumerate(names):
            x, y = (i % 7) * cell, (bg_i * 2 + i // 7) * cell
            sheet.paste(bg, (x, y, x + cell, y + cell))
            for j, size in enumerate((24, 48)):
                img = Image.fromarray(render(CURSORS[name][0][0], size), 'RGBa').convert('RGBA')
                sheet.paste(img, (x + 6 + j * 34, y + 24), img)
    sheet.save(path)

# ── Ablauf ───────────────────────────────────────────────────────────────────

def main():
    cur = os.path.join(OUT, 'cursors')
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(cur)
    # Inherits: Zeiger, die wir nicht zeichnen (z. B. Zoom), kommen aus Plasmas breeze_cursors.
    with open(os.path.join(OUT, 'index.theme'), 'w', encoding='utf-8') as f:
        f.write('[Icon Theme]\nName=Scintilla\nComment=Dark cursors with an ice blue outline\nInherits=breeze_cursors\n')
    for name, (frames, hot, aliases) in CURSORS.items():
        with open(os.path.join(cur, name), 'wb') as f:
            f.write(xcursor(frames, hot))
        for alias in aliases:
            os.symlink(name, os.path.join(cur, alias))
    if len(sys.argv) > 1:
        preview(sys.argv[1])
    print(f'{len(CURSORS)} cursors written to {os.path.normpath(OUT)}')

if __name__ == '__main__':
    main()
