"""Tests für die Parser (Doctor, Snapper, Nvidia, pci.ids, Repo-Pfad)."""

import unittest
from pathlib import Path

from scintilla_orbit import parsers

FIXTURES = Path(__file__).parent / "fixtures"


def fixture(name):
    return (FIXTURES / name).read_text(encoding="utf-8")


class DoctorTest(unittest.TestCase):
    def test_all_ok(self):
        result = parsers.parse_doctor(fixture("doctor-ok.txt"))
        self.assertEqual(result["header"], "Arch Linux · Kernel 7.3.8-zen1-1-zen")
        self.assertEqual(len(result["checks"]), 20)
        self.assertEqual(result["counts"]["OK"], 19)
        self.assertEqual(result["counts"]["NOTE"], 1)
        self.assertEqual((result["warnings"], result["failures"]), (0, 0))
        self.assertTrue(result["complete"])
        self.assertEqual(result["clean"], {"summary": "nothing to clean up", "items": []})
        self.assertEqual(result["updates"], {"known": True, "pacman": 0, "aur": 0, "total": 0, "source": "checked now"})

    def test_names_with_spaces(self):
        checks = parsers.parse_doctor(fixture("doctor-ok.txt"))["checks"]
        names = [c["name"] for c in checks]
        self.assertIn("Nvidia DKMS", names)
        self.assertIn("Secure Boot", names)
        self.assertIn("User units", names)
        dkms = next(c for c in checks if c["name"] == "Nvidia DKMS")
        self.assertEqual(dkms["detail"], "module built for all 2 installed kernels")

    def test_problems(self):
        result = parsers.parse_doctor(fixture("doctor-problems.txt"))
        self.assertEqual(result["counts"], {"OK": 2, "NOTE": 1, "WARN": 3, "FAIL": 1, "SKIP": 1})
        self.assertEqual((result["warnings"], result["failures"]), (3, 1))
        fail = next(c for c in result["checks"] if c["status"] == "FAIL")
        self.assertEqual(fail["name"], "Nvidia DKMS")
        self.assertTrue(fail["detail"].startswith("module not built"))
        self.assertEqual(result["clean"]["summary"], "2.1GB reclaimable")
        self.assertEqual(result["clean"]["items"][0], {"group": "pacman cache", "size": "1.6GB",
                                                       "text": "old package files (keeps the newest 2 versions)"})
        self.assertEqual(len(result["clean"]["items"]), 3)
        self.assertEqual(result["clean"]["items"][2], {"group": "Journal", "size": "",
                                                       "text": "logs older than 2 weeks (of 1.2GB in total)"})
        self.assertEqual(result["updates"]["total"], 14)
        self.assertEqual(result["updates"]["source"], "last sync 3h ago")

    def test_colors_are_stripped(self):
        line = "\x1b[1;38;2;159;203;143m[OK]    \x1b[0mKernel       \x1b[38;2;94;102;114mZen kernel 7.3\x1b[0m\n"
        checks = parsers.parse_doctor(line)["checks"]
        self.assertEqual(checks, [{"status": "OK", "name": "Kernel", "detail": "Zen kernel 7.3"}])

    def test_empty_and_garbage(self):
        for text in ("", "bash: scintilla-doctor: command not found\n"):
            result = parsers.parse_doctor(text)
            self.assertEqual(result["checks"], [])
            self.assertFalse(result["complete"])
            self.assertFalse(result["updates"]["known"])

    def test_updates_without_aur(self):
        result = parsers.parse_updates_detail("pacman: 3 pending (checked now)")
        self.assertEqual((result["pacman"], result["aur"], result["total"]), (3, 0, 3))


class SnapperTest(unittest.TestCase):
    def test_list(self):
        snaps = parsers.parse_snapper_csv(fixture("snapper-list.csv"))
        self.assertEqual([s["number"] for s in snaps], [4, 3, 2, 1])
        self.assertEqual(snaps[0]["description"], "Before driver update, manual")
        self.assertTrue(snaps[0]["important"])
        self.assertFalse(snaps[1]["important"])
        self.assertEqual(snaps[2]["type"], "pre")
        self.assertEqual(snaps[3]["date"], "2026-12-10 23:22:17")

    def test_empty(self):
        self.assertEqual(parsers.parse_snapper_csv(""), [])
        self.assertEqual(parsers.parse_snapper_csv("number,type,date,description,userdata\n0,single,,current,\n"), [])


class MiscTest(unittest.TestCase):
    def test_nvidia_version(self):
        self.assertEqual(parsers.parse_nvidia_version(fixture("nvidia-version.txt")), "620.85.02")
        self.assertEqual(parsers.parse_nvidia_version(""), "")

    def test_pci_name(self):
        ids = fixture("pci.ids")
        self.assertEqual(parsers.parse_pci_name(ids, "10de", "2d19"), "GB206M [GeForce RTX 5060 Max-Q / Mobile]")
        self.assertEqual(parsers.parse_pci_name(ids, "10de", "ffff"), "")

    def test_install_repo(self):
        self.assertEqual(parsers.parse_install_repo('x\nreadonly REPO="/home/u/code/scintilla-os"\n'), "/home/u/code/scintilla-os")
        self.assertEqual(parsers.parse_install_repo('readonly REPO="@REPO@"\n'), "")
        self.assertEqual(parsers.parse_install_repo(""), "")


class PowerStatusTest(unittest.TestCase):
    def test_power_status(self):
        text = ("mode=balanced\ngaming=no\nppd=balanced\nepp=balance_performance\nscx=lavd_1.1.5\nscx_flags=\n"
                "nvidia_pm=auto\nnvidia_status=suspended\nnoise\nother=1\n")
        self.assertEqual(parsers.parse_power_status(text), {
            "mode": "balanced", "gaming": False, "ppd": "balanced", "epp": "balance_performance", "scx": "lavd_1.1.5",
            "scxFlags": "", "nvidiaPm": "auto", "nvidiaStatus": "suspended"})
        self.assertEqual(parsers.parse_power_status(""), {})

    def test_pacman_local(self):
        entries = ["vulkan-intel-1:26.3.1-3", "lib32-vulkan-intel-1:26.3.1-3", "steam-1.0.0.87-3", "ALPM_DB_VERSION"]
        self.assertEqual(parsers.parse_pacman_local(entries), {"vulkan-intel", "lib32-vulkan-intel", "steam"})


class ProtonStatusTest(unittest.TestCase):
    def test_update(self):
        self.assertEqual(parsers.parse_proton_status(fixture("proton-update.txt")), {
            "valid": True, "installed": ["GE-Proton10-25", "GE-Proton10-20"], "latest": "GE-Proton10-26",
            "steamRunning": True})

    def test_empty_and_offline(self):
        empty = parsers.parse_proton_status(fixture("proton-empty.txt"))
        self.assertEqual((empty["valid"], empty["installed"], empty["latest"]), (True, [], "GE-Proton10-26"))
        offline = parsers.parse_proton_status(fixture("proton-offline.txt"))
        self.assertEqual((offline["installed"], offline["latest"], offline["steamRunning"]),
                         (["GE-Proton10-26"], "", False))

    def test_broken(self):
        self.assertFalse(parsers.parse_proton_status(fixture("proton-broken.txt"))["valid"])
        self.assertFalse(parsers.parse_proton_status("")["valid"])


if __name__ == "__main__":
    unittest.main()
