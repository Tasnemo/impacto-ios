"""Static checks for screen-capture texture ownership."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
RENDERER = (ROOT / "src/renderer/opengl/renderer.cpp").read_text(encoding="utf-8")
MOSAIC_H = (ROOT / "src/effects/mosaic.h").read_text(encoding="utf-8")
MOSAIC_CPP = (ROOT / "src/effects/mosaic.cpp").read_text(encoding="utf-8")
BLUR_H = (ROOT / "src/effects/blur.h").read_text(encoding="utf-8")
BLUR_CPP = (ROOT / "src/effects/blur.cpp").read_text(encoding="utf-8")


class ScreencapTextureOwnership(unittest.TestCase):
    def test_capture_checks_old_dimensions_and_loaded_sheets(self):
        self.assertIn("oldDesignWidth", RENDERER)
        self.assertIn("Profile::SpriteSheets", RENDERER)
        self.assertIn("textureBelongsToSheet", RENDERER)
        self.assertIn("dimensionsChanged", RENDERER)
        self.assertIn("glGenTextures(1, &sprite.Sheet.Texture)", RENDERER)

    def test_capture_logs_each_texture_id_once(self):
        self.assertIn("loggedCaptureTextures", RENDERER)
        self.assertIn("loggedCaptureTextures.insert(oldTexture).second", RENDERER)
        self.assertIn("CaptureScreencap texture={}", RENDERER)

    def test_effects_cannot_copy_and_clear_freed_names(self):
        for text in (MOSAIC_H, BLUR_H):
            self.assertIn("const MosaicEffect&", text) if "MosaicEffect" in text else self.assertIn("const BlurEffect&", text)
            self.assertIn("operator=(const", text)
        self.assertIn("CaptureSprite.Sheet.Texture = 0", MOSAIC_CPP)
        self.assertIn("BlurSprite.Sheet.Texture = 0", BLUR_CPP)


if __name__ == "__main__":
    unittest.main()
