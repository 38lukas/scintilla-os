"""Tests für die Datensammler mit nachgebauten /sys- und /proc-Ordnern."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from scintilla_orbit import collectors

FIXTURES = Path(__file__).parent / "fixtures"


# Legt eine Datei samt Ordnern an.
def put(root, path, text):
    target = Path(root, path.lstrip("/"))
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8")


class GpuTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        put(self.root, "/sys/bus/pci/devices/0000:00:02.0/vendor", "0x8086\n")
        put(self.root, "/sys/bus/pci/devices/0000:00:02.0/class", "0x030000\n")
        put(self.root, "/usr/share/hwdata/pci.ids", (FIXTURES / "pci.ids").read_text())

    def tearDown(self):
        self.tmp.cleanup()

    def add_nvidia(self, state, cls="0x030000", slot="0000:01:00.0"):
        base = f"/sys/bus/pci/devices/{slot}"
        put(self.root, f"{base}/vendor", "0x10de\n")
        put(self.root, f"{base}/class", f"{cls}\n")
        put(self.root, f"{base}/device", "0x2d19\n")
        put(self.root, f"{base}/power/runtime_status", f"{state}\n")

    def test_sleeping(self):
        self.add_nvidia("suspended")
        self.add_nvidia("active", cls="0x040300", slot="0000:01:00.1")  # Audio-Teil zählt nicht
        put(self.root, "/proc/driver/nvidia/version", (FIXTURES / "nvidia-version.txt").read_text())
        gpu = collectors.gpu_status(self.root)
        self.assertEqual((gpu["present"], gpu["state"], gpu["slot"]), (True, "sleeping", "0000:01:00.0"))
        self.assertEqual(gpu["name"], "GB206M [GeForce RTX 5060 Max-Q / Mobile]")
        self.assertEqual(gpu["driver"], "620.85.02")

    def test_active_without_driver(self):
        self.add_nvidia("active")
        gpu = collectors.gpu_status(self.root)
        self.assertEqual(gpu["state"], "active")
        self.assertEqual(gpu["driver"], "")

    def test_no_nvidia(self):
        gpu = collectors.gpu_status(self.root)
        self.assertFalse(gpu["present"])
        self.assertEqual(gpu["state"], "none")


class PowerTest(unittest.TestCase):
    def test_mains(self):
        with tempfile.TemporaryDirectory() as root:
            self.assertIsNone(collectors.mains_online(root))
            put(root, "/sys/class/power_supply/BAT0/type", "Battery\n")
            put(root, "/sys/class/power_supply/ACAD/type", "Mains\n")
            put(root, "/sys/class/power_supply/ACAD/online", "1\n")
            self.assertTrue(collectors.mains_online(root))


class GamingTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        for package in ("gamemode-1.8.2-3", "mangohud-0.8.4-1", "steam-1.0.0.87-3", "vulkan-icd-loader-1.4.363.0-1",
                        "nvidia-utils-620.85.02-1", "vulkan-intel-1:26.3.1-3", "lib32-vulkan-intel-1:26.3.1-3"):
            put(self.root, f"/var/lib/pacman/local/{package}/desc", "")
        for path in ("/usr/bin/prime-run", "/usr/share/vulkan/icd.d/nvidia_icd.json",
                     "/usr/share/vulkan/icd.d/intel_icd.json"):
            put(self.root, path, "")
        put(self.root, "/etc/group", "wheel:x:998:lukas\ngamemode:x:961:other,lukas\n")
        put(self.root, "/home/.local/share/applications/steam.desktop",
            "[Desktop Entry]\nExec=prime-run /usr/bin/steam %U\n[Desktop Action Store]\nExec=prime-run /usr/bin/steam steam://store\n")

    def tearDown(self):
        self.tmp.cleanup()

    def check(self, **kwargs):
        options = {"sysroot": self.root, "home": Path(self.root, "home"), "user": "lukas", "groups": {"gamemode"}}
        checks = collectors.gaming_checks(**{**options, **kwargs})
        return {check["name"]: (check["status"], check["detail"]) for check in checks}

    def test_complete_setup(self):
        checks = self.check()
        self.assertEqual(list(checks), ["prime-run", "GameMode", "MangoHud", "Vulkan", "Vulkan Nvidia", "Vulkan Intel", "Steam"])
        self.assertEqual({status for status, _ in checks.values()}, {"OK"})

    def test_group_needs_new_login(self):
        self.assertEqual(self.check(groups=set())["GameMode"],
                         ("WARN", "installed, but the gamemode group is not active yet. Log out and back in"))
        self.assertEqual(self.check(groups=set(), user="guest")["GameMode"],
                         ("WARN", "installed, but you are not in the gamemode group. Run: bash install.sh gaming"))

    def test_steam_launcher_without_prime_run(self):
        put(self.root, "/home/.local/share/applications/steam.desktop",
            "[Desktop Entry]\nExec=prime-run /usr/bin/steam %U\n[Desktop Action Store]\nExec=/usr/bin/steam steam://store\n")
        self.assertEqual(self.check()["Steam"][0], "WARN")
        os.remove(Path(self.root, "home/.local/share/applications/steam.desktop"))
        self.assertEqual(self.check()["Steam"][0], "WARN")

    def test_missing_parts(self):
        os.remove(Path(self.root, "usr/bin/prime-run"))
        os.remove(Path(self.root, "usr/share/vulkan/icd.d/nvidia_icd.json"))
        os.remove(Path(self.root, "var/lib/pacman/local/mangohud-0.8.4-1/desc"))
        os.rmdir(Path(self.root, "var/lib/pacman/local/mangohud-0.8.4-1"))
        os.remove(Path(self.root, "var/lib/pacman/local/vulkan-intel-1:26.3.1-3/desc"))
        os.rmdir(Path(self.root, "var/lib/pacman/local/vulkan-intel-1:26.3.1-3"))
        checks = self.check()
        warned = [name for name, (status, _) in checks.items() if status == "WARN"]
        # lib32-vulkan-intel allein zählt nicht als vulkan-intel.
        self.assertEqual(warned, ["prime-run", "MangoHud", "Vulkan Nvidia", "Vulkan Intel"])

    def test_empty_system_only_warns(self):
        with tempfile.TemporaryDirectory() as empty:
            checks = collectors.gaming_checks(sysroot=empty, home=empty, user="lukas", groups=set())
        self.assertEqual({check["status"] for check in checks}, {"WARN"})


class PowerHelperTest(unittest.TestCase):
    def test_missing_helper(self):
        status = collectors.power_status(helper="")
        self.assertEqual((status["available"], status["mode"], status["gaming"]), (False, "unknown", False))
        self.assertEqual(collectors.power_helper("/nonexistent/scintilla-power"), "")

    def test_status_from_helper(self):
        with tempfile.TemporaryDirectory() as root:
            helper = Path(root, "scintilla-power")
            helper.write_text("#!/bin/sh\n[ \"$1\" = status ] || exit 1\n"
                              "printf 'mode=gaming\\ngaming=yes\\nppd=performance\\nscx_flags=--performance\\n'\n")
            helper.chmod(0o755)
            status = collectors.power_status(collectors.power_helper(helper))
        self.assertEqual((status["available"], status["mode"], status["gaming"], status["ppd"], status["scxFlags"]),
                         (True, "gaming", True, "performance", "--performance"))


class ProtonTest(unittest.TestCase):
    def test_state(self):
        self.assertEqual(collectors.proton_state([], "GE-Proton10-26"), "none")
        self.assertEqual(collectors.proton_state([], ""), "none")
        self.assertEqual(collectors.proton_state(["GE-Proton10-25"], ""), "offline")
        self.assertEqual(collectors.proton_state(["GE-Proton10-26", "GE-Proton10-25"], "GE-Proton10-26"), "current")
        self.assertEqual(collectors.proton_state(["GE-Proton10-25"], "GE-Proton10-26"), "update")

    def test_missing_command(self):
        status = collectors.proton_status(helper="", fixture="")
        self.assertEqual((status["available"], status["state"]), (False, "missing"))

    def test_fixtures(self):
        cases = {"proton-update.txt": "update", "proton-empty.txt": "none", "proton-offline.txt": "offline",
                 "proton-broken.txt": "error"}
        for name, state in cases.items():
            status = collectors.proton_status(helper="", fixture=str(FIXTURES / name))
            self.assertEqual((status["available"], status["state"]), (True, state), name)

    def test_status_from_command(self):
        with tempfile.TemporaryDirectory() as root:
            helper = Path(root, "scintilla-proton")
            helper.write_text("#!/bin/sh\n[ \"$1\" = status ] || exit 1\n"
                              "printf 'installed=GE-Proton10-26\\nlatest=GE-Proton10-26\\nsteam_running=no\\n'\n")
            helper.chmod(0o755)
            status = collectors.proton_status(str(helper), fixture="")
            self.assertEqual((status["state"], status["installed"]), ("current", ["GE-Proton10-26"]))
            helper.write_text("#!/bin/sh\nexit 1\n")
            self.assertEqual(collectors.proton_status(str(helper), fixture="")["state"], "error")


class CacheTest(unittest.TestCase):
    def test_round_trip(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root, "sub", "doctor.json")
            self.assertIsNone(collectors.load_doctor_cache(path))
            data = {"checks": [{"status": "OK", "name": "Kernel", "detail": "x"}], "checkedAt": 1}
            collectors.save_doctor_cache(data, path)
            self.assertEqual(collectors.load_doctor_cache(path), data)
            path.write_text("not json")
            self.assertIsNone(collectors.load_doctor_cache(path))


class CommandTest(unittest.TestCase):
    def test_run_missing_command(self):
        self.assertEqual(collectors.run(["scintilla-orbit-no-such-command"]), (None, ""))

    def test_snapshots_without_snapper(self):
        with mock.patch.object(collectors, "find_command", return_value=""):
            result = collectors.snapshots()
        self.assertFalse(result["available"])
        self.assertIn("Snapper", result["reason"])

    def test_snapshots_not_readable(self):
        with mock.patch.object(collectors, "find_command", return_value="/usr/bin/snapper"), \
             mock.patch.object(collectors, "run", return_value=(1, "")):
            result = collectors.snapshots()
        self.assertFalse(result["available"])

    def test_commits_behind_without_repo(self):
        with tempfile.TemporaryDirectory() as root:
            self.assertIsNone(collectors.commits_behind(root))

    def test_repo_fallback(self):
        with mock.patch.object(collectors, "find_command", return_value=""):
            self.assertEqual(collectors.scintilla_repo(), str(collectors.DEFAULT_REPO))

    def test_system_stats_shape(self):
        stats = collectors.system_stats()
        for key in ("hostname", "kernel", "cpu", "ramTotal", "uptime", "battery", "disks"):
            self.assertIn(key, stats)
        self.assertTrue(any(d["mount"] == "/" for d in stats["disks"]))

    def test_user_name(self):
        self.assertIsInstance(collectors.user_name(), str)


if __name__ == "__main__":
    unittest.main()
