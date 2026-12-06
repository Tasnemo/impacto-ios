"""Static regression checks for SGHD real-data dialogue text diagnostics."""

import unittest
from pathlib import Path


REPO = Path(__file__).resolve().parents[2]


class SghdDialogueTextDiagnostics(unittest.TestCase):
    def test_dialogue_logs_render_inputs_before_text_gate(self):
        text = (REPO / "src/text/dialoguepage.cpp").read_text()
        self.assertIn('"DialogueText page', text)
        self.assertIn("Glyphs.size()", text)
        self.assertIn("first.DestRect", text)
        self.assertIn("first.Opacity", text)
        self.assertIn("first.Colors.TextColor", text)
        self.assertIn("GetDebugSheetTextureId", text)
        self.assertLess(text.index('"DialogueText page'),
                        text.index("if ((winType & 1 << 5) == 0)"))

    def test_sghd_font_sheet_is_exposed_to_diagnostics(self):
        text = (REPO / "src/text/fonts/font.h").read_text()
        self.assertIn("virtual uint32_t GetDebugSheetTextureId", text)
        self.assertIn("return Sheet.Texture", text)


if __name__ == "__main__":
    unittest.main()
