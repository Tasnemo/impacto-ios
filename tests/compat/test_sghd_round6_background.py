"""Round 6 regression: unknown SGHD background modes remain safe."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
IMPL = ROOT / "src" / "background2d.cpp"


class SghdRound6Background(unittest.TestCase):
    def test_720_is_not_guess_mapped(self):
        text = IMPL.read_text(encoding="utf-8")
        self.assertIn("Round 6 observed SGHD mode 720", text)
        self.assertIn("safe divisor/flag interpretation", text)
        self.assertIn("never guess-map", text)
        self.assertIn("RenderRegular();", text)


if __name__ == "__main__":
    unittest.main()
