"""Asset-free checks for the SGHD TITLE_CHIP.DDS title-art path."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
PROFILE = ROOT / "profiles/sghd/hud/titlemenu.lua"
SPRITES = ROOT / "profiles/sghd/sprites.lua"
RENDERER = ROOT / "src/games/sghd/titlemenu.cpp"


class SghdTitleArt(unittest.TestCase):
    def test_uses_verified_system_title_atlas_regions(self):
        title = PROFILE.read_text(encoding="utf-8")
        sprites = SPRITES.read_text(encoding="utf-8")
        self.assertIn('PreviewBackgroundSprite = "SghdTitleBackground"', title)
        self.assertIn('Path = { Mount = "system", Id = 30 }', sprites)
        # 1:1 with the 1920x1080 viewport (review: the 1932x1125 region squashed it)
        self.assertIn('Bounds = { X = 0, Y = 0, Width = 1920, Height = 1080 }', title)
        for name in ("Start", "Load", "Extra", "Config", "Help"):
            self.assertIn(f'"SghdTitleMenu{name}"', title)

    def test_renderer_draws_static_art_and_logs_numeric_snapshot(self):
        text = RENDERER.read_text(encoding="utf-8")
        self.assertIn("SW_TITLEDISPCT", text)
        self.assertNotIn("GetSpriteSheetDimensions", text)
        self.assertNotIn("drawOrder", text)
        self.assertNotIn("Renderer->DrawQuad(RectF(0", text)
        self.assertIn("system.mpk entry 30", text)

    def test_interactive_menu_forces_opaque_art_and_tracks_fade(self):
        text = RENDERER.read_text(encoding="utf-8")
        self.assertIn("float const alpha = InMainMenu", text)
        self.assertIn("? 1.0f", text)

    def test_title_texture_load_is_instrumented(self):
        text = (ROOT / "src/profile/sprites.cpp").read_text(encoding="utf-8")
        for field in ("archive={}", "entry={}", "success={}", "fourcc=0x{:08x}",
                      "decoded=({}, {})", "texture={}", "alphaCoverage={:.3f}",
                      "meanAlpha={:.3f}"):
            self.assertIn(field, text)


if __name__ == "__main__":
    unittest.main()
