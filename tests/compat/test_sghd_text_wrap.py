"""Regression checks for SGHD dialogue line layout."""

import unittest
from pathlib import Path


REPO = Path(__file__).resolve().parents[2]


def wrap_advances(advances, max_width, breakable):
    """Small synthetic equivalent of the parser's line-start decisions."""
    lines = []
    line_start = 0
    current = 0.0
    for index, advance in enumerate(advances):
        current += advance
        if current <= max_width:
            continue
        break_at = next(
            (candidate for candidate in range(index - 1, line_start - 1, -1)
             if breakable[candidate]),
            line_start,
        )
        if break_at == line_start and index > line_start:
            break_at = index
        lines.append((line_start, break_at))
        line_start = break_at
        current = sum(advances[line_start:index + 1])
    lines.append((line_start, len(advances)))
    return lines


class SghdTextWrap(unittest.TestCase):
    def test_long_word_forces_progress(self):
        lines = wrap_advances([40] * 7, 120, [False] * 7)
        self.assertEqual(lines, [(0, 3), (3, 6), (6, 7)])

    def test_space_is_preferred_over_character_split(self):
        lines = wrap_advances([40] * 7, 120,
                              [False, False, True, False, False, True, False])
        self.assertEqual(lines, [(0, 2), (2, 5), (5, 7)])

    def test_parser_uses_advances_and_reports_line_count(self):
        source = (REPO / "src/text/textparser.cpp").read_text()
        dialogue = (REPO / "src/text/dialoguepage.cpp").read_text()
        self.assertIn("glyph.DestRect.Right() - ModeInfo.WindowPos.x", source)
        self.assertIn("CurrentX -= offset;", source)
        self.assertIn("Glyphs.size() > LastLineStart + 1", source)
        self.assertIn("fontTexture={} lines={}", dialogue)

    def test_parser_wrap_diagnostics_are_numeric_and_per_message(self):
        source = (REPO / "src/text/textparser.cpp").read_text()
        self.assertIn('"TextParser wrap: page={}', source)
        self.assertIn("ModeInfo.MaxLineWidth", source)
        self.assertIn("MaxCurrentXReached", source)
        self.assertIn("WrapBreakSearched", source)
        self.assertIn("WrapBreakFound", source)

    def test_reflow_keeps_glyph_specific_geometry(self):
        source = (REPO / "src/text/textparser.cpp").read_text()
        self.assertIn("Glyphs[i].Move({-offset, 0.0f})", source)
        # the pen moves by the same offset as the glyphs (advance-based spacing)
        self.assertIn("CurrentX -= offset;", source)
        self.assertNotIn("CurrentX = Glyphs.back().DestRect.Right()", source)

    def test_forced_break_moves_to_ruby_chunk_start(self):
        source = (REPO / "src/text/textparser.cpp").read_text()
        self.assertIn("chunk.FirstBaseCharacter", source)
        self.assertIn("chunk.BaseLength == 0", source)

    def test_sghd_space_and_width_profile_evidence_are_preserved(self):
        charset = (REPO / "profiles/sghd/charset.lua").read_text(encoding="utf-8")
        evidence = (REPO / "tests/compat/fixtures/sghd_steam_evidence.json").read_text()
        self.assertIn("Spaces =", charset)
        self.assertIn('"max_line_width": 1280', evidence)

    def test_failed_break_search_logs_runtime_ids_and_flags(self):
        source = (REPO / "src/text/textparser.cpp").read_text()
        self.assertIn("TextParser wrap break search failed", source)
        self.assertIn("lastLineStart={}", source)
        self.assertIn("glyphs={}", source)
        self.assertIn("charId={}", source)
        self.assertIn("flags={}", source)
        self.assertIn("Glyphs[i].CharId", source)
        self.assertIn("StringToken::GetFlags(Glyphs[i].CharId)", source)

    def test_charset_load_logs_expected_sghd_flag_ids(self):
        source = (REPO / "src/profile/charset.cpp").read_text()
        header = (REPO / "src/text/text.h").read_text()
        self.assertIn('"Charset flags: entries={}', source)
        for glyph_id in (0, 63, 164, 193):
            self.assertIn(f"GetFlags({glyph_id})", source)
        self.assertIn("GetFlagEntryCount", header)

    def test_space_is_always_a_break_point(self):
        # Round 9: SGHD's SetNGmoji marks the space WordEndingPunct at runtime
        # (flags 5); a space must still be breakable or no English line wraps.
        source = (REPO / "src/text/textparser.cpp").read_text()
        self.assertIn("spaceBreakAllowed || !(curFlags & dontBreakOnFlags)", source)
        # ...but not when the next real glyph may not start a line (e.g. ”)
        self.assertIn("+CharacterTypeFlags::WordEndingPunct);", source)

    def test_sghd_spaces_are_not_word_starting_punct(self):
        gen = (REPO / "tools/gen_sghd_charset.py").read_text(encoding="utf-8")
        line = next(l for l in gen.splitlines() if l.startswith("WORD_STARTING ="))
        self.assertNotIn("\\u3000", line)
        self.assertNotIn("　", line)
        self.assertNotIn('" ', line)
        charset = (REPO / "profiles/sghd/charset.lua").read_text(encoding="utf-8")
        flag_call = charset[charset.index('AddCharsetFlag("'):]
        self.assertFalse(flag_call.startswith('AddCharsetFlag("　'))
        self.assertFalse(flag_call.startswith('AddCharsetFlag(" '))


if __name__ == "__main__":
    unittest.main()
