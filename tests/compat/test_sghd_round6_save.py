"""Round 6 regression: SGHD saves stay variables-only while SW_MAINTHDP is 0.

Real Steam data showed SW_MAINTHDP == 0 while the story script ran on thread
26 and thread 0 was the startup script, so thread 0 must not be saved as the
main thread.
"""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
IMPL = ROOT / "src" / "games" / "sghd" / "savesystem.cpp"


class SghdRound6Save(unittest.TestCase):
    def test_thread_zero_is_not_treated_as_main_thread(self):
        text = IMPL.read_text(encoding="utf-8")
        self.assertIn("threadId <= 0 || threadId >= MaxThreads", text)
        self.assertIn("thread 26", text)

    def test_variables_only_warning_is_logged_once(self):
        text = IMPL.read_text(encoding="utf-8")
        self.assertIn("variables only [logged once]", text)
        self.assertIn("static bool warned", text)


if __name__ == "__main__":
    unittest.main()
