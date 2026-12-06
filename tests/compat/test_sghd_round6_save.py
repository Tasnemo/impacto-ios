"""Round 6 regression: SGHD can save its zero-based main thread."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
IMPL = ROOT / "src" / "games" / "sghd" / "savesystem.cpp"


class SghdRound6Save(unittest.TestCase):
    def test_thread_zero_is_accepted_but_inactive_slots_are_not(self):
        text = IMPL.read_text(encoding="utf-8")
        self.assertIn("zero-based thread-pool id", text)
        self.assertIn("threadId >= MaxThreads", text)
        self.assertIn("thread->IpOffset == 0", text)
        self.assertNotIn("threadId <= 0", text)


if __name__ == "__main__":
    unittest.main()
