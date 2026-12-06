"""Static checks for Task K's asset-free stall diagnostics."""

from pathlib import Path
import unittest


ROOT = Path(__file__).parents[2]


class SghdStallHeartbeatTest(unittest.TestCase):
    def test_vm_heartbeat_contains_thread_and_page_snapshots(self):
        vm = (ROOT / "src/vm/vm.cpp").read_text()
        self.assertIn("ReportStallHeartbeat", vm)
        for field in ("ScriptBufferId", "IpOffset", "WaitCounter", "GroupId",
                      "Flags", "DialogueMessageGeneration", "ParallelStartGlyphCount"):
            self.assertIn(field, vm)
        self.assertIn("elapsed < 5.0f", vm)

    def test_dialogue_snapshot_is_numbers_only_and_voice_aware(self):
        vm = (ROOT / "src/vm/vm.cpp").read_text()
        for field in ("animState", "typewriterProgress", "glyphsShown",
                      "glyphsTotal", "fullyOpaque", "voicePlaying",
                      "voicePosition", "voiceDuration", "voiceSynced",
                      "parallelStartGlyphs", "voiceDecodeError"):
            self.assertIn(field, vm)

    def test_decode_errors_are_exposed_without_game_assets(self):
        stream = (ROOT / "src/audio/audiostream.h").read_text()
        vorbis = (ROOT / "src/audio/vorbisaudiostream.cpp").read_text()
        self.assertIn("bool DecodeError", stream)
        self.assertIn("DecodeError = true", vorbis)

    def test_frozen_voice_position_cannot_stall_reveal(self):
        # Review: a channel that reports Playing but never advances must
        # latch voice sync off; a missing channel must not be dereferenced.
        tw = (ROOT / "src/text/typewritereffect.cpp").read_text()
        self.assertIn("VoiceStallTimeout", tw)
        self.assertIn("VoiceSyncLatchedOff = true", tw)
        self.assertIn("voiceChannel ? voiceChannel->GetStream() : nullptr", tw)
        start = tw[tw.index("void TypewriterEffect::Start"):]
        self.assertIn("VoiceSyncLatchedOff = false", start[:start.index("}")])


if __name__ == "__main__":
    unittest.main()
