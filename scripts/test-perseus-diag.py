"""Run the device collector with synthetic hardware and no live services."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SOURCE = (Path(__file__).resolve().parents[1] /
          "pmaports-overlay/device/testing/perseus-diag/perseus-diag")


class SnapshotTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.data = self.root / "data"
        self.log = self.root / "var/log"
        self.log.mkdir(parents=True)
        self.name = "perseus-diag.txt"
        for name, text in [("proc/bus/input/devices", "N: Name=touch\nH: Handlers=event9\n"),
                           ("sys/class/drm/card0-DSI-1/status", "connected\n")]:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")

    def collect(self):
        script = SOURCE.read_text(encoding="utf-8")
        for prefix in ("/data", "/var/log", "/proc/", "/sys/"):
            script = script.replace(prefix, "$ROOT" + prefix)
        commands = "ip nmcli lsusb systemctl loginctl journalctl dmesg logger uptime uname"
        stubs = "".join(f"{cmd}() {{ return 1; }}\n" for cmd in commands.split())
        return subprocess.run(["sh", "-c", stubs + script], timeout=5, cwd=self.root,
                              env={"PATH": os.defpath, "ROOT": str(self.root)}).returncode

    def check_output(self, directory):
        path = directory / self.name
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        text = path.read_text(encoding="utf-8")
        for marker in ("N: Name=touch", "event9", "connected", "ssh / session",
                       "graphics / touch / session events"):
            self.assertIn(marker, text)
        self.assertEqual(list(directory.glob(".perseus-diag.*")), [])

    def test_replace(self):
        self.data.mkdir()
        (self.data / self.name).write_text("old", encoding="utf-8")
        self.assertEqual(self.collect(), 0)
        self.check_output(self.data)

    def test_fallback(self):
        self.assertEqual(self.collect(), 0)
        self.check_output(self.log)

    def test_directory_collision(self):
        (self.data / self.name).mkdir(parents=True)
        self.assertEqual(self.collect(), 0)
        self.check_output(self.log)
        self.assertEqual(list((self.data / self.name).iterdir()), [])

    def test_no_destination(self):
        (self.log / self.name).mkdir()
        self.assertNotEqual(self.collect(), 0)


if __name__ == "__main__":
    unittest.main()