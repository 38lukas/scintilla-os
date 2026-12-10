#!/usr/bin/env python3
# Scintilla OS: zeichnet das Funken-Logo und die App-Symbole als SVG nach assets/icons.
# Aufruf: python3 tools/make-icons.py   (Farben wie die Palette in steps/07-theme.sh)
import sys
out = sys.argv[1] if len(sys.argv) > 1 else "assets/icons"
O, BASE, TILE, RIM = '#D97757', '#121110', '#1E1C1B', '#33302D'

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
        # Im App-Symbol: dieselben Partikel wie im Logo, nur etwas größer, damit sie klein sichtbar bleiben.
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

tile = f'<rect x="6" y="6" width="116" height="116" rx="28" fill="{TILE}" stroke="{RIM}" stroke-width="2"/>'
badge = f'<circle cx="96" cy="96" r="23" fill="{O}" stroke="{TILE}" stroke-width="5"/>'
glyph = {
  'updates': f'<g fill="none" stroke="{BASE}" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"><path d="M85 93 A11.5 11.5 0 0 1 105.5 89"/><path d="M106 81.5 V89.5 H98"/><path d="M107 99 A11.5 11.5 0 0 1 86.5 103"/><path d="M86 110.5 V102.5 H94"/></g>',
  'snapshot': f'<g fill="none" stroke="{BASE}" stroke-width="4.5" stroke-linejoin="round"><rect x="83" y="88" width="26" height="18" rx="4"/><path d="M89.5 88 L92.5 83.5 H99.5 L102.5 88"/><circle cx="96" cy="97" r="5"/></g>',
  'install': f'<g fill="none" stroke="{BASE}" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"><path d="M96 82 V99"/><path d="M88.5 92 L96 99.5 L103.5 92"/><path d="M85 106 H107"/></g>',
}
for name, g in glyph.items():
    body = (tile + '\n  <g transform="translate(57 57) scale(0.155) translate(-512 -512)">\n  '
            + spark(False) + '\n  </g>\n  ' + badge + '\n  ' + g)
    open(f'{out}/scintilla-{name}.svg', 'w').write(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128">\n  {body}\n</svg>\n')
