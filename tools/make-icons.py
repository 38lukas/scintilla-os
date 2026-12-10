#!/usr/bin/env python3
# Scintilla OS: zeichnet das Funken-Logo und den Startknopf als SVG nach assets/icons.
# Aufruf: python3 tools/make-icons.py   (Farben wie die Palette in steps/07-theme.sh)
import sys
out = sys.argv[1] if len(sys.argv) > 1 else "assets/icons"
O = '#E2794E'

def star(x, y, s):
    w = s * 0.18
    return (f'M{x} {y-s} Q{x+w} {y-w} {x+s} {y} Q{x+w} {y+w} {x} {y+s} '
            f'Q{x-w} {y+w} {x-s} {y} Q{x-w} {y-w} {x} {y-s} Z')

def spark(full):
    # Koordinaten wie im Entwurf (1024er Raster, Mitte 512). Im kleinen Icon kräftigere Strahlen.
    w = 11 if full else 20
    a, b = 512 - w, 512 + w
    k = 7 if full else 13
    rays = (f'M512 205 L{b} 418 Q512 425 {a} 418 Z M512 819 L{b} 606 Q512 599 {a} 606 Z '
            f'M205 512 L418 {a} Q425 512 418 {b} Z M819 512 L606 {a} Q599 512 606 {b} Z '
            f'M372 372 L{458+k} {458-k} Q463 463 {458-k} {458+k} Z M652 372 L{566-k} {458-k} Q561 463 {566+k} {458+k} Z '
            f'M372 652 L{458+k} {566+k} Q463 561 {458-k} {566-k} Z M652 652 L{566-k} {566+k} Q561 561 {566+k} {566-k} Z')
    stars = [(703, 320, 24), (328, 430, 22), (695, 593, 22), (320, 703, 24)]
    dots = [(597, 292, 7), (427, 325, 9), (733, 423, 7), (290, 598, 7), (597, 697, 9), (427, 731, 7)]
    if not full:
        # Im Startknopf: dieselben Partikel wie im Logo, nur etwas größer, damit sie klein sichtbar bleiben.
        stars = [(x, y, s * 1.3) for x, y, s in stars]
        dots = [(x, y, r * 1.6) for x, y, r in dots]
    d = rays + ' ' + ' '.join(star(*t) for t in stars)
    s = [f'<path fill="{O}" d="{d}"/>',
         f'<rect x="462.5" y="462.5" width="99" height="99" rx="20" fill="{O}" transform="rotate(45 512 512)"/>']
    s += [f'<circle cx="{x}" cy="{y}" r="{r}" fill="{O}"/>' for x, y, r in dots]
    return '\n  '.join(s)

open(f'{out}/scintilla.svg', 'w').write(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="190 190 644 644" width="256" height="256">\n  {spark(True)}\n</svg>\n')

# Startknopf der Taskleiste: nur der Funke, in der kräftigeren Icon-Variante (bleibt bei 20 px lesbar).
open(f'{out}/scintilla-start.svg', 'w').write(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="190 190 644 644" width="256" height="256">\n  {spark(False)}\n</svg>\n')
