"""Runs tests/compat/hang_detector_harness.ps1: the smoke tool's hang detector
against fake logs and a really frozen window (Windows only, ~45 s)."""
import os
import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


class HangDetectorStatic(unittest.TestCase):
    def test_heartbeat_is_not_progress_and_capture_is_guarded(self):
        det = (ROOT / "tools/smoke_hang_detector.ps1").read_text(encoding="utf-8")
        self.assertIn("(?!.*StallHeartbeat)", det)
        self.assertIn("SMTO_ABORTIFHUNG", det)
        self.assertIn("windowHungAtHang", det)
        smoke = (ROOT / "tools/sghd_windows_smoke.ps1").read_text(encoding="utf-8")
        self.assertIn('smoke_hang_detector.ps1', smoke)
        self.assertNotIn("function Wait-WithHangDetection", smoke)
        guard = smoke[smoke.index("function Capture-Window"):]
        self.assertLess(guard.index("Test-WindowResponding"), guard.index("PrintWindow("))
        # review: the capture itself is time-limited (freeze mid-PrintWindow)
        self.assertIn("worker.Join(timeoutMs)", smoke)
        # review: a self-test-suspended game is resumed in the final cleanup
        final = smoke[smoke.rindex("finally {"):]
        self.assertIn("NtResumeProcess", final)
        for field in ("window_hung_at_hang", "last_log_line_age_seconds",
                      "skipped_screenshots"):
            self.assertIn(f'"{field}"', smoke)


@unittest.skipUnless(sys.platform == "win32", "needs Windows PowerShell and user32")
@unittest.skipUnless(os.environ.get("IMPACTO_RUN_HANG_HARNESS") == "1",
                     "slow desktop test (~45 s): set IMPACTO_RUN_HANG_HARNESS=1")
class HangDetectorHarness(unittest.TestCase):
    def test_harness_all_cases_pass(self):
        proc = subprocess.run(
            ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
             str(HERE / "hang_detector_harness.ps1")],
            capture_output=True, text=True, timeout=240)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("ALL PASS", proc.stdout)
        self.assertNotIn("FAIL ", proc.stdout)


if __name__ == "__main__":
    unittest.main()
