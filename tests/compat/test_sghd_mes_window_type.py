"""Round 7 regression: SGHD must not read message-window flags from W4422.

On real Steam data W4422 is a priority value (34 = 0x22), and treating it as
SW_MESWIN0TYPE set DontDrawText (bit 5), so dialogue text never drew.
"""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
SGHD = ROOT / "profiles" / "sghd" / "scriptvars.lua"
GAME = ROOT / "profiles" / "sghd" / "game.lua"


class SghdMesWindowType(unittest.TestCase):
    def test_window_type_is_overridden_and_paired_with_mode(self):
        text = SGHD.read_text(encoding="utf-8")
        typ = re.search(r"sv\.SW_MESWIN0TYPE\s*=\s*(\d+)", text)
        mode = re.search(r"sv\.SW_MESMODE0\s*=\s*(\d+)", text)
        self.assertIsNotNone(typ, "SGHD must override the common SW_MESWIN0TYPE")
        self.assertIsNotNone(mode)
        self.assertNotEqual(int(typ.group(1)), 4422)
        self.assertEqual(int(mode.group(1)), int(typ.group(1)) + 1)

    def test_sghd_overrides_load_after_common(self):
        text = GAME.read_text(encoding="utf-8")
        self.assertLess(text.index("/common/scriptvars.lua"),
                        text.index("/sghd/scriptvars.lua"))


if __name__ == "__main__":
    unittest.main()
