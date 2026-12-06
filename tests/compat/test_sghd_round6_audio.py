"""Round 6 regression: SGHD system SE uses the verified se.mpk archive."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
VFS = ROOT / "profiles" / "sghd" / "vfs.lua"


class SghdRound6Audio(unittest.TestCase):
    def test_sysse_aliases_se_archive(self):
        text = VFS.read_text(encoding="utf-8")
        mounts = dict(re.findall(
            r'\["(se|sysse)"\] = \{root\.BasePaths\.RootGamedataDir \.\. "/sghd/([^"]+)"\}',
            text,
        ))
        self.assertEqual(mounts, {"se": "se.mpk", "sysse": "se.mpk"})
        self.assertIn("no separate sysse archive", text)


if __name__ == "__main__":
    unittest.main()
