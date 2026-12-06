import pathlib
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools" / "sghd_windows_smoke.ps1"


class WindowsSmokeToolTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = SCRIPT.read_text(encoding="utf-8")

    def test_background_input_targets_window_with_return_scan_code(self):
        self.assertIn("PostMessage", self.text)
        self.assertIn("WM_KEYDOWN", self.text)
        self.assertIn("WM_KEYUP", self.text)
        self.assertRegex(self.text, r"scanCode\s*=.*0x001C0001")
        self.assertIn("UseFocusInput", self.text)

    def test_capture_is_dpi_aware_print_window(self):
        self.assertIn("SetProcessDPIAware", self.text)
        self.assertIn("PrintWindow", self.text)
        # PW_RENDERFULLCONTENT (2), now inside the time-limited C# capture
        self.assertRegex(self.text, r"PrintWindow\(hWnd,\s*hdc,\s*2\)")
        # ReleaseHdc before Save, or the PNG is empty (round 7)
        self.assertLess(self.text.index("g.ReleaseHdc(hdc)"),
                        self.text.index("bmp.Save(path"))

    def test_waits_for_readiness_and_reports_timing(self):
        self.assertIn("STUB instruction TitleMenu\\(type: 1\\)", self.text)
        self.assertIn("title_ready_seconds", self.text)
        self.assertIn("AdvanceSteps", self.text)
        self.assertIn("AdvanceIntervalSeconds", self.text)

    def test_long_run_mode_has_bounded_advances_and_progress_watchdog(self):
        self.assertRegex(self.text, r"ValidateRange\(0, 2000\)\]\[int\]\$AdvanceSteps")
        self.assertIn("ScreenshotEvery", self.text)
        self.assertIn("HangSeconds", self.text)
        self.assertIn("Wait-WithHangDetection", self.text)
        for field in ("scripts_loaded", "last_script", "messages_shown", "new_stub_counts",
                      "error_counts", "hang_detected", "hang_after_seconds", "advance_steps_done"):
            self.assertIn('"' + field + '"', self.text)

    def test_screenshots_are_not_taken_for_each_step_by_default(self):
        self.assertRegex(
            self.text,
            r"\$Screenshots\s+-and\s+\$ScreenshotEvery\s+-gt\s+0\s+-and\s+\(\$step\s+%\s+\$ScreenshotEvery\)"
        )
        self.assertIn("audio_silences_over_2s_count", self.text)

    def test_real_data_input_fixes(self):
        # Verified on real data (round 6): a key released in the same frame is
        # never seen, and an Enter sent before the title fade-in ends is lost.
        down = self.text.index("WM_KEYDOWN,")
        up = self.text.index("WM_KEYUP,", down)
        self.assertIn("Start-Sleep -Milliseconds 120", self.text[down:up])
        self.assertIn("Send-EnterUntilLogMarker", self.text)

    def test_audio_is_silent_by_default_but_still_captured(self):
        self.assertRegex(self.text, r'\[string\]\$Audio\s*=\s*"Capture"')
        self.assertIn("drivers=$driver", self.text)
        self.assertIn('"wave"', self.text)
        self.assertIn('"null"', self.text)
        self.assertIn("audio_clipped_samples", self.text)

    def test_audio_redirect_is_process_scoped_and_restored(self):
        self.assertIn('SetEnvironmentVariable("ALSOFT_CONF", $iniPath, "Process")', self.text)
        self.assertNotRegex(self.text, r'SetEnvironmentVariable\([^)]*"(User|Machine)"\)')
        launch = self.text.index("$proc = Start-Process")
        restore = self.text.index("$alsoftSaved[$k]", launch)
        self.assertLess(launch, restore)

    def test_no_machine_specific_game_path_is_embedded(self):
        self.assertNotRegex(self.text, r"[A-Za-z]:\\Users\\|Program Files|SteamLibrary")
        self.assertIn("EngineDir", self.text)


if __name__ == "__main__":
    unittest.main()
