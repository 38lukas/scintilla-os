"""Tests für das Addon Claude: Stream-JSON-Parser, Aufruf, Zustandsblock und orbit-run-Blöcke."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from scintilla_orbit import claude

FIXTURES = Path(__file__).parent / "fixtures"


# Füttert den Parser mit einer Fixture in krummen Stücken (wie aus einer Pipe) und sammelt die Ereignisse.
def replay(name, chunk=37):
    parser = claude.StreamParser()
    data = (FIXTURES / name).read_text(encoding="utf-8")
    events = []
    for start in range(0, len(data), chunk):
        events += parser.feed(data[start:start + chunk])
    return parser, events + parser.flush()


class StreamParserTest(unittest.TestCase):
    def test_conversation(self):
        parser, events = replay("claude-conversation.jsonl")
        self.assertEqual(events[0], {"kind": "session", "id": "5f1c2a7e-0d3b-4c41-9a8e-demo00000001"})
        tools = [e for e in events if e["kind"] == "tool"]
        self.assertEqual(tools, [{"kind": "tool", "verb": "runs %1",
                                  "detail": "journalctl -b -p 3 --no-pager | tail -n 40"}])
        # Text kommt nur aus den Deltas, nicht noch einmal aus dem assistant-Ereignis.
        text = "".join(e["text"] for e in events if e["kind"] == "text")
        self.assertEqual(text.count("Ich schaue mir die Fehler"), 1)
        self.assertEqual(text.count("nvidia-modeset"), 1)
        self.assertIn("seit dem letzten Start an.\n\nDer Großteil", text)
        result = events[-1]
        self.assertEqual(result["kind"], "result")
        self.assertTrue(result["ok"])
        self.assertEqual(result["error"], "")
        self.assertEqual(parser.session_id, "5f1c2a7e-0d3b-4c41-9a8e-demo00000001")

    def test_english_demo_conversation(self):
        # Die englische Fassung der Demo hat denselben Ablauf: ein Werkzeug, ein orbit-run-Block, Erfolg.
        _parser, events = replay("claude-conversation-en.jsonl")
        self.assertEqual([e["kind"] for e in events if e["kind"] != "text"], ["session", "tool", "result"])
        text = "".join(e["text"] for e in events if e["kind"] == "text")
        self.assertEqual([part["kind"] for part in claude.split_answer(text)], ["text", "run", "text"])
        self.assertTrue(events[-1]["ok"])

    def test_text_without_partial_messages(self):
        parser = claude.StreamParser()
        line = '{"type":"assistant","message":{"id":"m1","content":[{"type":"text","text":"OK"}]}}\n'
        self.assertEqual(parser.feed(line), [{"kind": "text", "text": "OK"}])

    def test_not_logged_in(self):
        # Echte Ausgabe von claude 2.1.341 ohne Anmeldung: Fehlertext nur im result, nicht doppelt.
        _parser, events = replay("claude-not-logged-in.jsonl")
        self.assertEqual([e["kind"] for e in events], ["session", "result"])
        self.assertFalse(events[-1]["ok"])
        self.assertEqual(events[-1]["error"], "not_logged_in")

    def test_limit(self):
        _parser, events = replay("claude-limit.jsonl")
        self.assertEqual(events[-1]["error"], "limit")

    def test_error_subtype(self):
        _parser, events = replay("claude-error.jsonl")
        self.assertFalse(events[-1]["ok"])
        self.assertEqual(events[-1]["text"], "error_max_turns")
        self.assertEqual(events[-1]["error"], "other")

    def test_garbage_is_skipped(self):
        parser = claude.StreamParser()
        self.assertEqual(parser.feed("not json\n[1,2]\n{\"type\":\"user\"}\n"), [])
        self.assertEqual(parser.feed('{"type":"system","subtype":"init","session_id":"s1"'), [])
        self.assertEqual(parser.flush(), [])

    def test_classify_error(self):
        self.assertEqual(claude.classify_error(stderr="Error: connect ECONNREFUSED"), "network")
        self.assertEqual(claude.classify_error("API Error: 429 rate_limit_error"), "limit")
        self.assertEqual(claude.classify_error("something odd"), "other")


class ArgsTest(unittest.TestCase):
    def test_new_chat(self):
        args = claude.build_args("Why?", "STATE", "de")
        self.assertEqual(args[:3], ["-p", "--output-format", "stream-json"])
        for flag in ("--verbose", "--include-partial-messages", "--strict-mcp-config"):
            self.assertIn(flag, args)
        self.assertEqual(args[args.index("--permission-mode") + 1], "dontAsk")
        self.assertEqual(args[args.index("--tools") + 1], "Read,Grep,Glob,Bash")
        self.assertNotIn("--resume", args)
        self.assertEqual(args[-2:], ["--", "Why?"])
        prompt = args[args.index("--append-system-prompt") + 1]
        self.assertIn("Answer in German", prompt)
        self.assertIn("orbit-run", prompt)
        self.assertTrue(prompt.endswith("STATE"))

    def test_resume(self):
        args = claude.build_args("-rf", "", "en", session_id="abc")
        self.assertEqual(args[args.index("--resume") + 1], "abc")
        # Eine Frage, die wie eine Option aussieht, bleibt eine Frage.
        self.assertEqual(args[-2:], ["--", "-rf"])
        self.assertIn("Answer in English", args[args.index("--append-system-prompt") + 1])

    def test_tools_are_read_only(self):
        allowed = ",".join(claude.ALLOWED_TOOLS)
        for word in ("Edit", "Write", "sudo", "rm ", "pacman -S", "systemctl start", "Bash(*)"):
            self.assertNotIn(word, allowed)
        for tool in ("Edit", "Write", "WebFetch"):
            self.assertIn(tool, claude.DISALLOWED_TOOLS)

    def test_find_claude(self):
        with tempfile.TemporaryDirectory() as root, mock.patch("shutil.which", return_value=None):
            local = Path(root, "claude")
            self.assertEqual(claude.find_claude(local), "")
            local.write_text("#!/bin/sh\n")
            os.chmod(local, 0o755)
            self.assertEqual(claude.find_claude(local), str(local))


class ContextTest(unittest.TestCase):
    SYSTEM = {"hostname": "orbit", "kernel": "7.3.8-zen1-1-zen", "uptime": 7500, "cpu": 12.0,
              "ramUsed": 6.1e9, "ramTotal": 16e9, "ramPercent": 38.0, "temp": 54.2,
              "battery": {"present": True, "percent": 80, "plugged": True},
              "disks": [{"mount": "/", "used": 120e9, "total": 500e9, "percent": 24.0}]}
    HEALTH = {"checkedAt": 1000, "checks": [
        {"status": "OK", "name": "Storage", "detail": "fine"},
        {"status": "WARN", "name": "Journal", "detail": "41 error lines since boot"},
        {"status": "FAIL", "name": "Nvidia DKMS", "detail": "module not built"}]}

    def test_full_context(self):
        text = claude.build_context(
            self.SYSTEM, {"present": True, "name": "RTX 5060", "driver": "620.85.02", "state": "sleeping",
                          "rawState": "suspended"},
            {"available": True, "mode": "balanced", "ppd": "balanced", "epp": "balance_performance",
             "scx": "scx_lavd", "nvidiaStatus": "suspended"},
            self.HEALTH, {"known": True, "pacman": 12, "aur": 2, "commits": 3},
            {"items": [{"number": 42, "date": "2026-12-10 18:00", "description": "pre update"}]}, now=1000 + 300)
        for part in ("Host orbit, kernel 7.3.8-zen1-1-zen, up 2h 5m", "RAM 6.1 GB of 16.0 GB (38%)",
                     "CPU temp 54 °C", "Battery 80%, on AC", "Disk /: 120.0 GB of 500.0 GB used (24%)",
                     "Nvidia: RTX 5060, driver 620.85.02, sleeping", "Power mode: balanced",
                     "Updates: pacman 12, AUR 2", "3 commits not applied", "Last snapshot: #42",
                     "scintilla-doctor (5 min ago): 2 warnings/failures", "[WARN] Journal: 41 error lines",
                     "[FAIL] Nvidia DKMS"):
            self.assertIn(part, text)
        self.assertNotIn("Storage", text)

    def test_empty_context(self):
        self.assertEqual(claude.build_context(), "")
        self.assertEqual(claude.system_prompt("", "en"), claude.SYSTEM_PROMPT.format(language="English"))

    def test_suggestions(self):
        result = claude.suggestions(self.HEALTH, {"state": "active"}, {"total": 4})
        self.assertEqual(result, [claude.SUGGEST_JOURNAL, claude.SUGGEST_NVIDIA, claude.SUGGEST_FAILURES])
        self.assertEqual(claude.suggestions(), claude.SUGGEST_GENERAL[:claude.MAX_SUGGESTIONS])


class SplitAnswerTest(unittest.TestCase):
    def test_run_blocks(self):
        text = ("Try this:\n\n```orbit-run\nsudo journalctl --vacuum-time=2weeks\n```\n\nThen:\n"
                "```bash\nls\n```\n```orbit-run\nscintilla-doctor\n```")
        self.assertEqual(claude.split_answer(text), [
            {"kind": "text", "text": "Try this:"},
            {"kind": "run", "text": "sudo journalctl --vacuum-time=2weeks"},
            {"kind": "text", "text": "Then:\n```bash\nls\n```"},
            {"kind": "run", "text": "scintilla-doctor"},
        ])

    def test_open_block_stays_text(self):
        self.assertEqual(claude.split_answer("Run:\n```orbit-run\nsudo pac"),
                         [{"kind": "text", "text": "Run:\n```orbit-run\nsudo pac"}])
        self.assertEqual(claude.split_answer(""), [])

    def test_describe_tool(self):
        self.assertEqual(claude.describe_tool("Read", {"file_path": "/etc/fstab"}), ("reads %1", "/etc/fstab"))
        verb, detail = claude.describe_tool("Bash", {"command": "x" * 200})
        self.assertEqual(len(detail), claude.TOOL_DETAIL_MAX)
        self.assertEqual(claude.describe_tool("Other", None), ("Other %1", ""))


if __name__ == "__main__":
    unittest.main()
