"""Static guards for SGHD character sprite verification diagnostics."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
CHARACTER = (ROOT / "src" / "character2d.cpp").read_text(encoding="utf-8")
HEADER = (ROOT / "src" / "character2d.h").read_text(encoding="utf-8")
GAME = (ROOT / "src" / "game.cpp").read_text(encoding="utf-8")
GRAPHICS = (ROOT / "src" / "vm" / "inst_graphics2d.cpp").read_text(encoding="utf-8")


class SghdCharaDiagnostics(unittest.TestCase):
    def test_load_completion_reports_result_and_texture_dimensions(self):
        self.assertIn("SGHD CHAload complete", CHARACTER)
        for field in ("result", "CharaSpriteSheet.Texture", "CharaTexture.Width",
                      "CharaTexture.Height"):
            self.assertIn(field, CHARACTER)

    def test_render_snapshot_is_gated_and_change_only(self):
        self.assertIn("LogRenderState", HEADER + CHARACTER)
        self.assertIn("SGHD chara slot=", CHARACTER)
        self.assertIn("have[slot] && last[slot] == current", CHARACTER)
        self.assertIn("CheckLogConfig(LogLevel::Debug, LogChannel::Render)",
                      CHARACTER + GAME)

    def test_vm_operations_are_covered(self):
        for name in ("CHAload", "CHAswap", "CHAcopy", "CHArelease"):
            self.assertIn(f'LogCharaOperation("{name}"', GRAPHICS)


if __name__ == "__main__":
    unittest.main()
