"""Terminal-Ausgabe ohne Qt (damit testbar): ANSI-Farben, \\r-Fortschrittszeilen, Fragen der Skripte erkennen."""

import codecs
import html
import re

MAX_LINES = 5000
# Unvollständige Escape-Folgen länger als das sind kaputt und werden verworfen.
MAX_PENDING = 4096

# Standardfarben 30–37 und 90–97 als Namen der Theme-Farben (Theme.consolePalette).
ANSI_NAMES = ("fgDim", "red", "green", "yellow", "blue", "magenta", "cyan", "fg")
BRIGHT_NAMES = ("fgMuted", "red", "green", "yellow", "blue", "magenta", "cyan", "fg")

# Stil einer Zelle: (Vordergrund, fett, blass, unterstrichen); Vordergrund ist None, ein Name oder (r, g, b).
DEFAULT_STYLE = (None, False, False, False)

_CTRL = re.compile(r"[\x00-\x1f\x7f]")
_CSI_FINAL = re.compile(r"[\x40-\x7e]")

_ASK = re.compile(r"^\[\?\]\s+(?P<text>.*?)(?:\s+\[(?P<keys>[^\[\]]+)\])?\s*$")
_SUDO = re.compile(r"(?i)^(?:\[sudo\]\s.*|.*\bpasswor[dt]\b[^:]*):\s*$")
_SELECT = re.compile(r"(?i)^(?:::\s*)?(?P<text>.*?)\s*\((?:default|standard|voreinstellung)=(?P<default>[^)]*)\):?\s*$")
_KEYS = re.compile(r"^(?:::\s*)?(?P<text>.*?)\s*\[(?P<keys>[A-Za-z](?:/[A-Za-z])+)\]:?\s*$")
_PARU = re.compile(r"^==>\s*$")

CLOSE_TEXT = "Press Enter to close."
CLAUDE_TEXT = "Ask Claude"
KEY_LABELS = {"y": "Yes", "j": "Yes", "n": "No", "l": "List packages", "a": "All"}


class Line:
    __slots__ = ("cells", "html")

    def __init__(self):
        self.cells = []
        self.html = None

    def text(self):
        return "".join(char for char, _ in self.cells)


# Ein schlichtes Terminal ohne festen Bildschirm: Zeilen wachsen nach unten, der Cursor kann zurück.
class Screen:
    def __init__(self, max_lines=MAX_LINES):
        self.max_lines = max_lines
        self.lines = [Line()]
        self.row = 0
        self.col = 0
        self.style = DEFAULT_STYLE
        # Verworfene Zeilen oben, damit Zeilennummern über das Kürzen hinweg gleich bleiben.
        self.dropped = 0
        self._pending = ""
        self._decoder = codecs.getincrementaldecoder("utf-8")("replace")

    # Verarbeitet rohe Bytes aus der PTY.
    def feed(self, data):
        text = self._pending + self._decoder.decode(data)
        self._pending = ""
        i, end = 0, len(text)
        while i < end:
            match = _CTRL.search(text, i)
            stop = match.start() if match else end
            if stop > i:
                self._write(text[i:stop])
            if not match:
                break
            char = text[stop]
            i = stop + 1
            if char == "\x1b":
                i = self._escape(text, stop)
                if i < 0:
                    rest = text[stop:]
                    self._pending = rest if len(rest) <= MAX_PENDING else ""
                    break
            elif char == "\n":
                self._newline()
            elif char == "\r":
                self.col = 0
            elif char == "\b":
                self.col = max(0, self.col - 1)
            elif char == "\t":
                self._write(" " * (8 - self.col % 8))

    # Absolute Nummer der Cursorzeile (zählt verworfene Zeilen mit).
    def cursor_row(self):
        return self.dropped + self.row

    # Text der Zeile, in der der Cursor steht (dort stehen offene Fragen).
    def cursor_text(self):
        return self.lines[self.row].text()

    # Ganzer Text ohne Farben, zum Kopieren.
    def plain_text(self):
        return "\n".join(line.text().rstrip() for line in self.lines).rstrip("\n") + "\n"

    # Leert den Zwischenspeicher des HTML (z. B. nach neuen Farben).
    def invalidate(self):
        for line in self.lines:
            line.html = None

    # Schreibt sichtbare Zeichen ab der Cursorposition und überschreibt, was dort stand.
    def _write(self, run):
        line = self.lines[self.row]
        cells = line.cells
        if self.col > len(cells):
            cells.extend([(" ", DEFAULT_STYLE)] * (self.col - len(cells)))
        cells[self.col:self.col + len(run)] = [(char, self.style) for char in run]
        self.col += len(run)
        line.html = None

    # Neue Zeile; der Cursor steht danach am Anfang (wie mit onlcr der PTY).
    def _newline(self):
        self.row += 1
        self.col = 0
        if self.row == len(self.lines):
            self.lines.append(Line())
        excess = len(self.lines) - self.max_lines
        if excess > 0:
            del self.lines[:excess]
            self.row -= excess
            self.dropped += excess

    # Wertet eine Escape-Folge ab Position start aus; gibt das Ende zurück, -1 wenn sie noch unvollständig ist.
    def _escape(self, text, start):
        if start + 1 >= len(text):
            return -1
        kind = text[start + 1]
        if kind == "[":
            final = _CSI_FINAL.search(text, start + 2)
            if not final:
                return -1
            self._csi(text[start + 2:final.start()], text[final.start()])
            return final.start() + 1
        if kind == "]":
            bell = text.find("\x07", start + 2)
            st = text.find("\x1b\\", start + 2)
            ends = [pos + 1 for pos in (bell,) if pos >= 0] + [pos + 2 for pos in (st,) if pos >= 0]
            return min(ends) if ends else -1
        if kind in "()*+":
            return start + 3 if start + 2 < len(text) else -1
        return start + 2

    # Steuerfolgen: Farben, Löschen in der Zeile, Cursor bewegen; alles andere wird ignoriert.
    def _csi(self, params, final):
        if params.startswith(("?", ">", "=")):
            return
        numbers = [int(part) if part.isdigit() else 0 for part in params.split(";")] if params else []
        count = max(1, numbers[0]) if numbers else 1
        line = self.lines[self.row]
        if final == "m":
            self._sgr(numbers or [0])
        elif final == "K":
            mode = numbers[0] if numbers else 0
            if mode == 0:
                del line.cells[self.col:]
            elif mode == 1:
                line.cells[:self.col + 1] = [(" ", DEFAULT_STYLE)] * min(self.col + 1, len(line.cells))
            else:
                line.cells.clear()
            line.html = None
        elif final == "A":
            self.row = max(0, self.row - count)
        elif final == "B":
            self.row = min(len(self.lines) - 1, self.row + count)
        elif final == "C":
            self.col += count
        elif final == "D":
            self.col = max(0, self.col - count)
        elif final == "G":
            self.col = count - 1

    # Setzt Farbe und Schrift (SGR).
    def _sgr(self, numbers):
        fg, bold, faint, underline = self.style
        i = 0
        while i < len(numbers):
            n = numbers[i]
            if n == 0:
                fg, bold, faint, underline = DEFAULT_STYLE
            elif n == 1:
                bold = True
            elif n == 2:
                faint = True
            elif n == 22:
                bold = faint = False
            elif n == 4:
                underline = True
            elif n == 24:
                underline = False
            elif 30 <= n <= 37:
                fg = ANSI_NAMES[n - 30]
            elif 90 <= n <= 97:
                fg = BRIGHT_NAMES[n - 90]
            elif n == 39:
                fg = None
            elif n in (38, 48):
                color, i = _extended_color(numbers, i)
                if n == 38:
                    fg = color
                continue
            i += 1
        self.style = (fg, bold, faint, underline)


# Liest 38;2;r;g;b oder 38;5;n ab Position i; gibt (Farbe, nächste Position) zurück.
def _extended_color(numbers, i):
    mode = numbers[i + 1] if i + 1 < len(numbers) else 0
    if mode == 2 and i + 4 < len(numbers):
        return tuple(max(0, min(255, value)) for value in numbers[i + 2:i + 5]), i + 5
    if mode == 5 and i + 2 < len(numbers):
        return _color_256(numbers[i + 2]), i + 3
    return None, len(numbers)


# Farbe aus der 256er-Palette: 0–15 als Theme-Name, sonst als RGB.
def _color_256(n):
    if n < 8:
        return ANSI_NAMES[n]
    if n < 16:
        return BRIGHT_NAMES[n - 8]
    if n < 232:
        n -= 16
        steps = (0, 95, 135, 175, 215, 255)
        return steps[n // 36], steps[n // 6 % 6], steps[n % 6]
    gray = 8 + (min(n, 255) - 232) * 10
    return gray, gray, gray


# "#rrggbb" (auch "#aarrggbb" von Qt) als (r, g, b).
def _rgb(hex_color):
    value = hex_color.lstrip("#")[-6:]
    return int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16)


# Nächste Theme-Farbe zu einem RGB-Wert (Name).
def nearest_color(rgb, palette):
    best, best_distance = None, None
    for name, value in palette.items():
        r, g, b = _rgb(value)
        distance = (r - rgb[0]) ** 2 + (g - rgb[1]) ** 2 + (b - rgb[2]) ** 2
        if best_distance is None or distance < best_distance:
            best, best_distance = name, distance
    return best


# Setzt Zeilen als Rich Text für Qt um; Farben nur aus der Palette (Name -> "#rrggbb").
class HtmlRenderer:
    def __init__(self, palette=None):
        self.palette = dict(palette or {})
        self._nearest = {}

    # Neue Palette; danach muss der Bildschirm neu gerendert werden (Screen.invalidate).
    def set_palette(self, palette):
        self.palette = dict(palette)
        self._nearest = {}

    # Ganzer Bildschirm als HTML; Zeilen werden zwischengespeichert, bis sie sich ändern.
    def render(self, screen):
        parts = []
        for line in screen.lines:
            if line.html is None:
                line.html = self.line_html(line.cells)
            parts.append(line.html)
        while parts and not parts[-1]:
            parts.pop()
        return '<div style="white-space:pre-wrap">' + "<br>".join(parts) + "</div>"

    # Eine Zeile als HTML, gleiche Stile zu einem span zusammengefasst.
    def line_html(self, cells):
        out, run, style = [], [], None
        for char, cell_style in cells:
            if cell_style != style and run:
                out.append(self._span("".join(run), style))
                run = []
            style = cell_style
            run.append(char)
        if run:
            out.append(self._span("".join(run), style))
        return "".join(out)

    def _span(self, text, style):
        text = html.escape(text, quote=False)
        css = []
        fg, bold, faint, underline = style
        color = self._color(fg, faint)
        if color:
            css.append("color:" + color)
        if bold:
            css.append("font-weight:700")
        if underline:
            css.append("text-decoration:underline")
        return f'<span style="{";".join(css)}">{text}</span>' if css else text

    # Farbe zu einem Stil: Name direkt, RGB auf die nächste Theme-Farbe, blass ohne Farbe = fgDim.
    def _color(self, fg, faint):
        if fg is None:
            return self.palette.get("fgDim") if faint else None
        if isinstance(fg, tuple):
            if fg not in self._nearest:
                self._nearest[fg] = nearest_color(fg, self.palette) if self.palette else None
            fg = self._nearest[fg]
        return self.palette.get(fg) if fg else None


# Knöpfe zu Tasten wie "a/y/N/l": Großbuchstabe ist der Standard und schickt nur Enter.
def _options(keys, scintilla):
    letters = [key for key in keys.split("/") if key]
    has_default = any(key.isupper() for key in letters) and any(key.islower() for key in letters)
    options = []
    for key in letters:
        default = has_default and key.isupper()
        label = KEY_LABELS.get(key.lower(), key.upper())
        if key.lower() == "a" and scintilla:
            label = "All incl. Scintilla"
        options.append({"key": key, "label": label, "default": default, "send": "" if default else key.lower(),
                        "action": "send"})
    return options


# Erkennt eine offene Frage in der Cursorzeile; gibt ein Dict für die Oberfläche zurück oder None.
# kind: choice, enter, password, select, input, close (automatisch beantworten), claude.
def detect_prompt(line):
    line = line.rstrip("\n")
    if not line.strip():
        return None
    match = _ASK.match(line)
    if match:
        text, keys = match["text"].strip(), match["keys"]
        if text == CLOSE_TEXT:
            return {"kind": "close", "text": text, "options": []}
        if text.startswith(CLAUDE_TEXT):
            return {"kind": "claude", "text": text, "options": [
                {"key": "", "label": "Ask Claude", "default": True, "send": "n", "action": "claude"},
                {"key": "n", "label": "No", "default": False, "send": "n", "action": "send"}]}
        if keys:
            return {"kind": "choice", "text": text, "options": _options(keys, scintilla=True)}
        return {"kind": "enter", "text": text, "options": [
            {"key": "", "label": "Continue", "default": True, "send": "", "action": "send"}]}
    if _SUDO.match(line):
        return {"kind": "password", "text": line.strip(), "options": []}
    match = _SELECT.match(line)
    if match:
        default = match["default"].strip()
        return {"kind": "select", "text": match["text"].strip() or line.strip(), "options": [
            {"key": "", "label": "Default (%1)" if default else "Default", "arg": default, "default": True,
             "send": "", "action": "send"}]}
    match = _KEYS.match(line)
    if match:
        return {"kind": "choice", "text": match["text"].strip() or line.strip(),
                "options": _options(match["keys"], scintilla=False)}
    if _PARU.match(line):
        return {"kind": "input", "text": "Enter a value (empty for none)", "options": [
            {"key": "", "label": "Continue", "default": True, "send": "", "action": "send"}]}
    return None
