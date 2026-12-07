"""The engine log must reach disk per line: the Windows smoke test's title
steps and hang detector read it while the game runs (round 14: a buffered
'press start' line arrived 4 s late, so a retry press selected START)."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class LogFlush(unittest.TestCase):
    def test_log_lines_are_flushed(self):
        log = (ROOT / "src/log.cpp").read_text(encoding="utf-8")
        body = log[log.index("void LogToFile"):]
        body = body[:body.index("\n}\n")]
        self.assertLess(body.index("FileLogStream->Write("),
                        body.index("FileLogStream->Flush();"))

    def test_log_stream_is_locked_and_reentry_safe(self):
        # The watchdog thread logs concurrently with the main thread, and a
        # failing Write logs through ImpLog back into LogToFile.
        log = (ROOT / "src/log.cpp").read_text(encoding="utf-8")
        body = log[log.index("void LogToFile"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("static std::mutex FileLogMutex;", log)
        self.assertLess(body.index("if (inLogToFile) return;"),
                        body.index("std::lock_guard<std::mutex> lock(FileLogMutex);"))
        self.assertLess(body.index("std::lock_guard<std::mutex> lock(FileLogMutex);"),
                        body.index("FileLogStream->Write("))
        self.assertEqual(log.count("FileLogStream.reset("), 2)
        self.assertEqual(log.count("lock(FileLogMutex)"), 4)

    def test_streams_expose_flush(self):
        stream = (ROOT / "src/io/stream.h").read_text(encoding="utf-8")
        self.assertIn("virtual void Flush() {}", stream)
        phys = (ROOT / "src/io/physicalfilestream.h").read_text(encoding="utf-8")
        self.assertIn("void Flush() override { FileStream.flush(); }", phys)

    def test_smoke_tool_reports_thermal_sleep(self):
        smoke = (ROOT / "tools/sghd_windows_smoke.ps1").read_text(encoding="utf-8")
        self.assertIn('"system_sleep_events" = Get-PowerEventCount $runStartedAt 42', smoke)
        self.assertIn('"thermal_events" = Get-PowerEventCount $runStartedAt 88', smoke)
        self.assertIn('ProviderName = "Microsoft-Windows-Kernel-Power"', smoke)

    def test_smoke_tool_does_not_double_press_on_title(self):
        smoke = (ROOT / "tools/sghd_windows_smoke.ps1").read_text(encoding="utf-8")
        self.assertIn("$timer.Elapsed.TotalSeconds + 4)", smoke)


if __name__ == "__main__":
    unittest.main()
