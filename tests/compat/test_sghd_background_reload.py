"""Regression guard for reloading an earlier SGHD background on a reused surface."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
GRAPHICS = (ROOT / "src" / "vm" / "inst_graphics2d.cpp").read_text(encoding="utf-8")
BACKGROUND = (ROOT / "src" / "background2d.h").read_text(encoding="utf-8")


class SghdBackgroundReload(unittest.TestCase):
    def test_bgload_uses_surface_owned_id(self):
        self.assertIn("LoadedBackgroundId != backgroundId", GRAPHICS)
        self.assertIn("LoadBackgroundAsync(backgroundId)", GRAPHICS)

    def test_bgcopy_uses_surface_owned_id(self):
        self.assertIn("LoadedBackgroundId != bgId", GRAPHICS)

    def test_background_exposes_surface_load_identity(self):
        self.assertIn("bool LoadBackgroundAsync(uint32_t bgId);", BACKGROUND)
        self.assertIn("int LoadedBackgroundId = -1;", BACKGROUND)


if __name__ == "__main__":
    unittest.main()
