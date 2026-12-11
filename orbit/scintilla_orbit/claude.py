"""Addon Claude: Aufruf von Claude Code (claude -p), Systemkontext und Stream-JSON-Parser, ohne Qt (damit testbar)."""

import json
import os
import re
import shutil
import time
from pathlib import Path

from .collectors import CACHE_DIR

# Eigener leerer Ordner, damit kein Projekt-CLAUDE.md fremde Regeln mitbringt.
WORK_DIR = CACHE_DIR / "claude"
LOCAL_BIN = Path.home() / ".local" / "bin" / "claude"
RUN_FENCE = "orbit-run"
INSTALL_HINT = "bash install.sh claude"

# Eingebaute Werkzeuge, die es überhaupt gibt; Bash nur mit den Mustern aus ALLOWED_TOOLS.
TOOLS = "Read,Grep,Glob,Bash"
ALLOWED_TOOLS = [
    "Read", "Grep", "Glob",
    "Bash(journalctl)", "Bash(journalctl *)",
    "Bash(systemctl status *)", "Bash(systemctl --failed)", "Bash(systemctl --failed *)",
    "Bash(systemctl --user status *)", "Bash(systemctl --user --failed)",
    "Bash(pacman -Q)", "Bash(pacman -Q *)", "Bash(pacman -Qi *)",
    "Bash(scintilla-doctor)", "Bash(scintilla-power status)", "Bash(scintilla-proton status)",
    "Bash(df)", "Bash(df *)", "Bash(free)", "Bash(free *)", "Bash(lsblk)", "Bash(lsblk *)",
    "Bash(uname)", "Bash(uname *)",
    # Zum Filtern hinter einer Pipe, z. B. "journalctl -b -p 3 | tail -n 40".
    "Bash(head *)", "Bash(tail *)", "Bash(grep *)", "Bash(wc *)",
]
# journalctl kann mit diesen Optionen Dateien löschen oder drehen; geheime Schlüssel bleiben ungelesen.
DISALLOWED_TOOLS = [
    "Edit", "Write", "NotebookEdit", "WebFetch", "WebSearch",
    "Bash(journalctl --vacuum*)", "Bash(journalctl --rotate*)", "Bash(journalctl --flush*)",
    "Read(~/.ssh/**)", "Read(~/.gnupg/**)",
]

SYSTEM_PROMPT = (
    "You are the assistant inside Scintilla Orbit, the dashboard of Scintilla OS (Arch Linux, KDE Plasma, "
    "Nvidia hybrid laptop). Answer in {language}, briefly. You may run the read-only tools you have. "
    "Never run anything that changes the system. When a fix needs a command, propose it in a fenced code block "
    "with the info string `orbit-run` (one command per block), explain what it does and whether it needs sudo; "
    "the user runs it with a button."
)
LANGUAGE_NAMES = {"de": "German", "en": "English"}

# Vorschläge bei leerem Chat; die Oberfläche übersetzt sie.
SUGGEST_JOURNAL = "Why are there so many errors in the journal?"
SUGGEST_NVIDIA = "Why does my Nvidia GPU not go to sleep?"
SUGGEST_FAILURES = "What do the failed checks mean and how do I fix them?"
SUGGEST_UPDATES = "Is it safe to install the pending updates now?"
SUGGEST_GENERAL = ["How is my system doing?", "What takes up the most disk space?",
                   "How do I get the most out of my battery?"]
SUGGESTIONS = [SUGGEST_JOURNAL, SUGGEST_NVIDIA, SUGGEST_FAILURES, SUGGEST_UPDATES, *SUGGEST_GENERAL]
MAX_SUGGESTIONS = 3

# Kurze Namen für Werkzeug-Zeilen; die Oberfläche übersetzt "reads %1" usw.
TOOL_VERBS = {"Bash": "runs %1", "Read": "reads %1", "Grep": "searches %1", "Glob": "lists %1"}
TOOL_DETAIL_MAX = 80

# Meldungen zu den Fehlerarten aus classify_error; die Oberfläche übersetzt sie.
ERROR_TEXTS = {
    "not_logged_in": "Claude Code is not logged in. Open Konsole, run claude and log in with /login.",
    "limit": "Your Claude usage limit is reached. Try again later.",
    "network": "No connection to Claude. Check the network and try again.",
}


# ── Aufruf ───────────────────────────────────────────────────────────────────

# Findet claude im PATH oder in ~/.local/bin (leer, wenn es fehlt).
def find_claude(local=LOCAL_BIN):
    found = shutil.which("claude")
    if found:
        return found
    return str(local) if os.access(local, os.X_OK) else ""


# System-Prompt samt Zustandsblock in der Sprache der Oberfläche.
def system_prompt(context, language):
    prompt = SYSTEM_PROMPT.format(language=LANGUAGE_NAMES.get(language, "English"))
    return f"{prompt}\n\n{context}" if context else prompt


# Argumente für "claude -p"; mit session_id geht die Unterhaltung weiter.
def build_args(question, context, language, session_id=""):
    args = ["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
            "--permission-mode", "dontAsk", "--strict-mcp-config",
            "--tools", TOOLS,
            # Einzelne Argumente, weil Muster wie "Bash(df *)" Leerzeichen enthalten.
            "--allowedTools", *ALLOWED_TOOLS,
            "--disallowedTools", *DISALLOWED_TOOLS,
            "--append-system-prompt", system_prompt(context, language)]
    if session_id:
        args += ["--resume", session_id]
    return [*args, "--", question]


# ── Systemkontext ────────────────────────────────────────────────────────────

# Bytes als GB mit einer Nachkommastelle.
def _gb(value):
    return f"{(value or 0) / 1e9:.1f} GB"


# Laufzeit als "2d 3h" / "4h 10m".
def _uptime(seconds):
    seconds = int(seconds or 0)
    days, hours, minutes = seconds // 86400, seconds % 86400 // 3600, seconds % 3600 // 60
    return f"{days}d {hours}h" if days else f"{hours}h {minutes}m"


# Kompakter Zustandsblock aus den Daten, die Orbit ohnehin sammelt.
def build_context(system=None, gpu=None, power=None, health=None, updates=None, snapshots=None, now=None):
    system, gpu, power = system or {}, gpu or {}, power or {}
    health, updates, snapshots = health or {}, updates or {}, snapshots or {}
    now = time.time() if now is None else now
    lines = ["Current system state (collected by Scintilla Orbit):"]
    if system:
        lines.append(f"- Host {system.get('hostname', '?')}, kernel {system.get('kernel', '?')}, "
                     f"up {_uptime(system.get('uptime'))}")
        temp = system.get("temp")
        lines.append(f"- CPU {system.get('cpu', 0):.0f}%, RAM {_gb(system.get('ramUsed'))} of "
                     f"{_gb(system.get('ramTotal'))} ({system.get('ramPercent', 0):.0f}%)"
                     + (f", CPU temp {temp:.0f} °C" if isinstance(temp, (int, float)) else ""))
        bat = system.get("battery") or {}
        if bat.get("present"):
            lines.append(f"- Battery {bat.get('percent')}%, {'on AC' if bat.get('plugged') else 'on battery'}")
        for disk in system.get("disks") or []:
            lines.append(f"- Disk {disk['mount']}: {_gb(disk['used'])} of {_gb(disk['total'])} used "
                         f"({disk['percent']:.0f}%)")
    if gpu.get("present"):
        driver = gpu.get("driver") or "not loaded"
        lines.append(f"- Nvidia: {gpu.get('name')}, driver {driver}, {gpu.get('state')} "
                     f"(runtime_status {gpu.get('rawState') or '?'})")
    if power.get("available"):
        lines.append(f"- Power mode: {power.get('mode')} (ppd {power.get('ppd') or '?'}, epp {power.get('epp') or '?'}, "
                     f"scx {power.get('scx') or 'off'}, nvidia {power.get('nvidiaStatus') or '?'})")
    if updates.get("known"):
        lines.append(f"- Updates: pacman {updates.get('pacman', 0)}, AUR {updates.get('aur', 0)}")
    if (updates.get("commits") or -1) > 0:
        lines.append(f"- Scintilla OS repo: {updates['commits']} commits not applied yet")
    items = snapshots.get("items") or []
    if items:
        last = items[0]
        lines.append(f"- Last snapshot: #{last['number']} {last.get('date', '')} {last.get('description', '')}".rstrip())
    checks = [c for c in health.get("checks") or [] if c.get("status") in ("WARN", "FAIL")]
    if health.get("checkedAt"):
        minutes = max(0, int((now - health["checkedAt"]) / 60))
        lines.append(f"- scintilla-doctor ({minutes} min ago): "
                     + ("no warnings or failures" if not checks else f"{len(checks)} warnings/failures"))
        lines += [f"  [{c['status']}] {c['name']}: {c['detail']}" for c in checks]
    return "\n".join(lines) if len(lines) > 1 else ""


# Vorschläge passend zum Zustand, die wichtigsten zuerst.
def suggestions(health=None, gpu=None, updates=None):
    checks = (health or {}).get("checks") or []
    bad = {c.get("name") for c in checks if c.get("status") in ("WARN", "FAIL")}
    result = []
    if "Journal" in bad:
        result.append(SUGGEST_JOURNAL)
    if (gpu or {}).get("state") == "active":
        result.append(SUGGEST_NVIDIA)
    if any(c.get("status") == "FAIL" for c in checks):
        result.append(SUGGEST_FAILURES)
    if ((updates or {}).get("total") or 0) > 0:
        result.append(SUGGEST_UPDATES)
    result += [text for text in SUGGEST_GENERAL if text not in result]
    return result[:MAX_SUGGESTIONS]


# ── Antworten zerlegen ───────────────────────────────────────────────────────

# Teilt eine Antwort in Markdown und orbit-run-Befehle; offene Blöcke bleiben Markdown, bis sie zu sind.
def split_answer(text):
    parts = []
    pattern = re.compile(r"^```" + re.escape(RUN_FENCE) + r"[ \t]*\n(.*?)\n```[ \t]*$", re.M | re.S)
    pos = 0
    for match in pattern.finditer(text or ""):
        before = text[pos:match.start()].strip()
        if before:
            parts.append({"kind": "text", "text": before})
        command = match.group(1).strip()
        if command:
            parts.append({"kind": "run", "text": command})
        pos = match.end()
    rest = (text or "")[pos:].strip()
    if rest:
        parts.append({"kind": "text", "text": rest})
    return parts


# Kurze Beschreibung eines Werkzeug-Aufrufs: (Vorlage, Detail), z. B. ("runs %1", "journalctl -p 3").
def describe_tool(name, tool_input):
    tool_input = tool_input if isinstance(tool_input, dict) else {}
    detail = (tool_input.get("command") or tool_input.get("file_path") or tool_input.get("pattern")
              or tool_input.get("path") or "")
    detail = " ".join(str(detail).split())
    if len(detail) > TOOL_DETAIL_MAX:
        detail = detail[:TOOL_DETAIL_MAX - 1] + "…"
    return TOOL_VERBS.get(name, name + " %1"), detail


# Ordnet einen Fehler einer verständlichen Meldung zu: not_logged_in, limit, network oder other.
def classify_error(text="", api_error="", stderr=""):
    blob = " ".join([text or "", api_error or "", stderr or ""]).lower()
    if any(key in blob for key in ("not logged in", "no_credential", "authentication", "/login", "oauth")):
        return "not_logged_in"
    if any(key in blob for key in ("limit", "rate_limit", "quota", "overloaded", "429")):
        return "limit"
    if any(key in blob for key in ("network", "connect", "econn", "enotfound", "timed out", "timeout", "dns")):
        return "network"
    return "other"


class StreamParser:
    """Liest die Zeilen von "claude -p --output-format stream-json" und macht daraus einfache Ereignisse.

    Ereignisse (dicts mit "kind"): session (id), text (Stück einer Antwort), tool (verb, detail),
    result (ok, text, error, session).
    """

    def __init__(self):
        self._buffer = ""
        self._streamed = set()
        self._had_text = False
        self.session_id = ""

    # Nimmt einen Teil der Ausgabe an und gibt die Ereignisse der vollständigen Zeilen zurück.
    def feed(self, chunk):
        self._buffer += chunk
        *lines, self._buffer = self._buffer.split("\n")
        events = []
        for line in lines:
            events += self.parse_line(line)
        return events

    # Rest ohne Zeilenende (nach dem Prozessende).
    def flush(self):
        line, self._buffer = self._buffer, ""
        return self.parse_line(line)

    # Wertet eine JSON-Zeile aus; Unbekanntes und Kaputtes wird übersprungen.
    def parse_line(self, line):
        try:
            event = json.loads(line)
        except ValueError:
            return []
        if not isinstance(event, dict):
            return []
        kind = event.get("type")
        if kind == "system" and event.get("subtype") == "init":
            self.session_id = event.get("session_id") or self.session_id
            return [{"kind": "session", "id": self.session_id}]
        if kind == "stream_event":
            return self._stream_event(event.get("event") or {})
        if kind == "assistant":
            return self._assistant(event)
        if kind == "result":
            self.session_id = event.get("session_id") or self.session_id
            failed = bool(event.get("is_error")) or event.get("subtype") != "success"
            text = event.get("result") or ""
            error = classify_error(text, event.get("api_error") or "") if failed else ""
            if failed and not text:
                text = ", ".join(event.get("errors") or []) or event.get("subtype") or ""
            return [{"kind": "result", "ok": not failed, "text": text, "error": error, "session": self.session_id}]
        return []

    # Teilstücke beim Schreiben: nur Text-Deltas zählen, Werkzeuge kommen vollständig im assistant-Ereignis.
    def _stream_event(self, inner):
        if inner.get("type") == "message_start":
            message_id = (inner.get("message") or {}).get("id")
            if message_id:
                self._streamed.add(message_id)
            # Neue Nachricht nach Text: Absatz, damit zwei Antworten nicht zusammenkleben.
            if self._had_text:
                return [{"kind": "text", "text": "\n\n"}]
        elif inner.get("type") == "content_block_delta":
            delta = inner.get("delta") or {}
            if delta.get("type") == "text_delta" and delta.get("text"):
                self._had_text = True
                return [{"kind": "text", "text": delta["text"]}]
        return []

    # Vollständige Nachricht: Werkzeug-Aufrufe; Text nur, wenn er nicht schon gestreamt wurde.
    def _assistant(self, event):
        message = event.get("message") or {}
        streamed = message.get("id") in self._streamed
        events = []
        for block in message.get("content") or []:
            if block.get("type") == "tool_use":
                verb, detail = describe_tool(block.get("name", ""), block.get("input"))
                events.append({"kind": "tool", "verb": verb, "detail": detail})
            elif block.get("type") == "text" and block.get("text") and not streamed and not event.get("error"):
                self._had_text = True
                events.append({"kind": "text", "text": block["text"]})
        return events
