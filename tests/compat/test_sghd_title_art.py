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
        self.assertIn("TitleArt sheet={} sprites={} background={} surface={} alpha={:.3f}", text)
        self.assertIn("design=({}, {}) texture=({}, {}) drawOrder={}", text)
        self.assertIn("LoggedArtworkAlpha", text)
        self.assertIn("system.mpk entry 30", text)

    def test_interactive_menu_forces_opaque_art_and_tracks_fade(self):
        text = RENDERER.read_text(encoding="utf-8")
        self.assertIn("float const alpha = InMainMenu", text)
        self.assertIn("? 1.0f", text)
        self.assertIn("std::abs(LoggedArtworkAlpha - alpha)", text)

    def test_title_clears_transparent_atlas_margins(self):
        text = RENDERER.read_text(encoding="utf-8")
        self.assertIn("TITLE_CHIP has transparent margins", text)
        self.assertIn("glm::vec4(0.025f, 0.04f, 0.075f, 1.0f)", text)


if __name__ == "__main__":
    unittest.main()
