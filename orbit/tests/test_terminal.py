"""Tests für die Terminal-Umsetzung (ANSI, \\r-Zeilen, Fragen erkennen)."""

import unittest

from scintilla_orbit import terminal

PALETTE = {"fg": "#E6E1D8", "fgMuted": "#B5ADA3", "fgDim": "#6B6560", "accent": "#E2794E", "red": "#E06C75",
           "green": "#A9BC85", "yellow": "#E6CB78", "blue": "#7FA3C8", "magenta": "#C3A6E8", "cyan": "#7FB8B0"}
ACCENT = "\x1b[1;38;2;226;121;78m"
RESET = "\x1b[0m"


def screen_of(*chunks):
    screen = terminal.Screen()
    for chunk in chunks:
        screen.feed(chunk.encode() if isinstance(chunk, str) else chunk)
    return screen


class ScreenTest(unittest.TestCase):
    def test_plain_lines(self):
        screen = screen_of("one\r\ntwo\r\n")
        self.assertEqual([line.text() for line in screen.lines], ["one", "two", ""])

    def test_carriage_return_overwrites(self):
        screen = screen_of("progress  10%\rprogress 100%\r\n")
        self.assertEqual(screen.lines[0].text(), "progress 100%")

    def test_erase_to_end_of_line(self):
        screen = screen_of("downloading long name\r\x1b[Kdone\r\n")
        self.assertEqual(screen.lines[0].text(), "done")

    def test_cursor_up_rewrites_earlier_line(self):
        screen = screen_of("a  50%\r\nb  10%\r\n\x1b[2A\ra 100%\r\n")
        self.assertEqual([line.text() for line in screen.lines[:2]], ["a 100%", "b  10%"])

    def test_true_color_and_bold(self):
        screen = screen_of(f"{ACCENT}[?]{RESET} plain")
        self.assertEqual(screen.lines[0].cells[0][1], ((226, 121, 78), True, False, False))
        self.assertEqual(screen.lines[0].cells[-1][1], terminal.DEFAULT_STYLE)

    def test_escape_split_across_chunks(self):
        screen = screen_of("x\x1b[1;38;2;2", "24;108;117mred\x1b[0m")
        self.assertEqual(screen.cursor_text(), "xred")
        self.assertEqual(screen.lines[0].cells[1][1][0], (224, 108, 117))

    def test_utf8_split_across_chunks(self):
        data = "── Result ──".encode()
        screen = screen_of(data[:2], data[2:])
        self.assertEqual(screen.cursor_text(), "── Result ──")

    def test_osc_and_private_modes_ignored(self):
        screen = screen_of("\x1b]0;title\x07\x1b[?25lok\x1b[?25h")
        self.assertEqual(screen.cursor_text(), "ok")

    def test_line_limit_keeps_row_numbers(self):
        screen = terminal.Screen(max_lines=3)
        screen.feed(b"1\r\n2\r\n3\r\n4\r\n5")
        self.assertEqual([line.text() for line in screen.lines], ["3", "4", "5"])
        self.assertEqual(screen.cursor_row(), 4)

    def test_plain_text(self):
        self.assertEqual(screen_of(f"{ACCENT}a{RESET}  \r\nb\r\n").plain_text(), "a\nb\n")


class HtmlTest(unittest.TestCase):
    def test_maps_true_color_to_theme(self):
        renderer = terminal.HtmlRenderer(PALETTE)
        out = renderer.render(screen_of(f"{ACCENT}[?]{RESET} <ok> & done"))
        self.assertIn('<span style="color:#E2794E;font-weight:700">[?]</span>', out)
        self.assertIn(" &lt;ok&gt; &amp; done", out)

    def test_nearest_color(self):
        self.assertEqual(terminal.nearest_color((230, 200, 120), PALETTE), "yellow")
        self.assertEqual(terminal.nearest_color((107, 101, 96), PALETTE), "fgDim")

    def test_standard_colors_and_faint(self):
        renderer = terminal.HtmlRenderer(PALETTE)
        out = renderer.render(screen_of("\x1b[32mgreen\x1b[0m \x1b[2mdim\x1b[0m"))
        self.assertIn('<span style="color:#A9BC85">green</span>', out)
        self.assertIn('<span style="color:#6B6560">dim</span>', out)


class PromptTest(unittest.TestCase):
    def test_scintilla_update_question(self):
        prompt = terminal.detect_prompt("[?] Install updates now?  [a/y/N/l] ")
        self.assertEqual(prompt["kind"], "choice")
        self.assertEqual(prompt["text"], "Install updates now?")
        self.assertEqual([o["label"] for o in prompt["options"]], ["All incl. Scintilla", "Yes", "No", "List packages"])
        self.assertEqual([o["send"] for o in prompt["options"]], ["a", "y", "", "l"])
        self.assertEqual([o["default"] for o in prompt["options"]], [False, False, True, False])

    def test_enter_only(self):
        prompt = terminal.detect_prompt("[?] Continue when ready. ")
        self.assertEqual((prompt["kind"], prompt["options"][0]["label"]), ("enter", "Continue"))

    def test_close_and_claude(self):
        self.assertEqual(terminal.detect_prompt("[?] Press Enter to close. ")["kind"], "close")
        claude = terminal.detect_prompt("[?] Ask Claude about the problems?  [y/N] ")
        self.assertEqual(claude["kind"], "claude")
        self.assertEqual([o["action"] for o in claude["options"]], ["claude", "send"])
        self.assertTrue(all(o["send"] == "n" for o in claude["options"]))

    def test_sudo_prompts(self):
        for line in ("[sudo] Passwort für lukas: ", "[sudo] password for lukas: ", "Password: "):
            self.assertEqual(terminal.detect_prompt(line)["kind"], "password", line)

    def test_pacman_questions(self):
        prompt = terminal.detect_prompt(":: Installation fortsetzen? [J/n] ")
        self.assertEqual(prompt["kind"], "choice")
        self.assertEqual([(o["label"], o["send"]) for o in prompt["options"]], [("Yes", ""), ("No", "n")])
        self.assertEqual(terminal.detect_prompt(":: Proceed with installation? [Y/n] ")["options"][1]["send"], "n")
        select = terminal.detect_prompt("Enter a selection (default=all): ")
        self.assertEqual((select["kind"], select["options"][0]["label"], select["options"][0]["arg"]),
                         ("select", "Default (%1)", "all"))

    def test_paru_input(self):
        self.assertEqual(terminal.detect_prompt("==> ")["kind"], "input")

    def test_no_prompt(self):
        for line in ("", "[OK]      Kernel       linux-zen", "downloading  45%"):
            self.assertIsNone(terminal.detect_prompt(line), line)

    def test_prompt_after_colors(self):
        screen = screen_of(f"{ACCENT}[?]{RESET} \x1b[1mPull before installing?{RESET}  [y/N] ")
        self.assertEqual(terminal.detect_prompt(screen.cursor_text())["text"], "Pull before installing?")


if __name__ == "__main__":
    unittest.main()
