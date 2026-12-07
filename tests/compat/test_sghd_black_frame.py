"""Static guards for SGHD late-black-frame diagnostics."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
GAME = (ROOT / "src/game.cpp").read_text(encoding="utf-8")
BACKGROUND = (ROOT / "src/background2d.cpp").read_text(encoding="utf-8")


class SghdBlackFrameDiagnostics(unittest.TestCase):
    def test_change_only_bank_snapshot_covers_fullscreen_state(self):
        self.assertIn("SGHD fullscreen bank=", GAME)
        self.assertIn("bankState[bank] != lastBank[bank]", GAME)
        for field in ("SW_BG1DISP", "SW_BG1SURF", "SW_BG1NO", "SW_BG1PRI",
                      "SW_BG1FADETYPE", "SW_BG1FADECT", "SW_BG1MASKNO",
                      "SW_BG1ALPHA"):
            self.assertIn(field, GAME)

    def test_change_only_screen_snapshot_covers_masks_and_effects(self):
        self.assertIn("SGHD fullscreen screen", GAME)
        self.assertIn("screenState != lastScreen", GAME)
        for field in ("SW_RESTARTMASK", "SW_MASK1ALPHA", "SW_FEATHERING",
                      "SW_FEATHERING2", "SW_MOSAIC", "SF_MASK_CAPTURE"):
            self.assertIn(field, GAME)

    def test_background_load_reports_solid_color_and_dimensions(self):
        self.assertIn("SGHD BG load complete", BACKGROUND)
        self.assertIn("solid={}", BACKGROUND)
        self.assertIn("BgTexture.Width == 1 && BgTexture.Height == 1", BACKGROUND)

    def test_unknown_display_mode_keeps_loaded_background_visible(self):
        self.assertIn("unknown display-mode values", BACKGROUND)
        self.assertIn("TransformState.Position = -state.Position", BACKGROUND)
        self.assertNotIn("RenderSprite.Bounds = RectF(0.0f, 0.0f, 0.0f, 0.0f);", BACKGROUND)


if __name__ == "__main__":
    unittest.main()
