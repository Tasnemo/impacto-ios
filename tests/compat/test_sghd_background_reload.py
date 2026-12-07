"""Regression guard for reloading an earlier SGHD background on a reused surface
(round 17: a scene returning to an earlier background drew an empty surface)."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
GRAPHICS = (ROOT / "src" / "vm" / "inst_graphics2d.cpp").read_text(encoding="utf-8")
BACKGROUND_H = (ROOT / "src" / "background2d.h").read_text(encoding="utf-8")
BACKGROUND = (ROOT / "src" / "background2d.cpp").read_text(encoding="utf-8")


def body(text, start):
    part = text[text.index(start):]
    return part[:part.index("\n}\n")]


class SghdBackgroundReload(unittest.TestCase):
    def test_every_bg_load_instruction_uses_the_shared_check(self):
        for inst, call in (("VmInstruction(InstLoadPic)",
                            "BackgroundLoadNeeded(surfaceId, surfaceId, fileId)"),
                           ("VmInstruction(InstBGload)",
                            "BackgroundLoadNeeded(bgBufId, actualBufId, backgroundId)"),
                           ("VmInstruction(InstBGcopy)",
                            "BackgroundLoadNeeded(dstSurfId, dstBufferId, bgId)")):
            self.assertIn(call, body(GRAPHICS, inst), inst)

    def test_surface_identity_is_sghd_only(self):
        check = body(GRAPHICS, "static bool BackgroundLoadNeeded(")
        self.assertIn("!= InstructionSet::SGHD)\n    return bankRecord != bgId;", check)
        self.assertIn("LoadedBackgroundId != bgId) return true;", check)
        # When no load is needed, the bank record follows the surface.
        self.assertIn("bankRecord = bgId;\n  return false;", check)

    def test_loaded_id_recorded_on_every_load_path(self):
        self.assertIn("int LoadedBackgroundId = -1;", BACKGROUND_H)
        self.assertIn("int LoadingBackgroundId = -1;", BACKGROUND_H)
        self.assertIn("LoadingBackgroundId = static_cast<int>(bgId);",
                      body(BACKGROUND, "bool Background2D::LoadSync("))
        self.assertIn("LoadingBackgroundId = -1;",
                      body(BACKGROUND, "void Background2D::LoadSolidColor("))
        self.assertIn("LoadedBackgroundId = result ? LoadingBackgroundId : -1;", BACKGROUND)
        self.assertIn("LoadedBackgroundId = -1;",
                      body(BACKGROUND, "void Background2D::UnloadSync("))
        self.assertNotIn("LoadBackgroundAsync", GRAPHICS + BACKGROUND + BACKGROUND_H)


if __name__ == "__main__":
    unittest.main()
