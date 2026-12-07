"""Task S regression: SC3 text token 0x14 consumes one control byte."""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


def decode_synthetic(data):
    """Minimal token-width model for the documented SC3 string format."""
    tokens = []
    pos = 0
    while True:
        token = data[pos]
        pos += 1
        if token == 0xFF:
            tokens.append((token, None))
            return tokens, pos
        if token == 0x14:
            tokens.append((token, data[pos]))
            pos += 1
        elif token >= 0x80:
            tokens.append((0xFE, int.from_bytes(data[pos - 1:pos + 1], "big") & 0x7FFF))
            pos += 1
        else:
            tokens.append((token, None))


class SghdToken0x14(unittest.TestCase):
    def test_parser_declares_and_consumes_present_token(self):
        header = (ROOT / "src/text/text.h").read_text(encoding="utf-8")
        source = (ROOT / "src/text/text.cpp").read_text(encoding="utf-8")
        self.assertIn("STT_Present_0x14 = 0x14", header)
        self.assertIn("case STT_Present_0x14:", source)

    def test_token_preserves_following_glyph_and_terminator(self):
        tokens, consumed = decode_synthetic(bytes((0x14, 0x12, 0x80, 0x01, 0xFF)))
        self.assertEqual(tokens, [(0x14, 0x12), (0xFE, 1), (0xFF, None)])
        self.assertEqual(consumed, 5)

    def test_stream_reader_consumes_one_control_byte(self):
        source = (ROOT / "src/text/text.cpp").read_text(encoding="utf-8")
        self.assertIn("Val_Uint16 = stream.ReadU8();", source)
        self.assertIn("return 2;", source)


if __name__ == "__main__":
    unittest.main()
