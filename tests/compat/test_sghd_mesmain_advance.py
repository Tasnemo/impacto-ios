"""Static checks for the Task L MesMain advance-stall fix."""

from pathlib import Path
import unittest


ROOT = Path(__file__).parents[2]


class SghdMesMainAdvanceTest(unittest.TestCase):
    def test_non_playing_voice_does_not_create_sync_wait(self):
        page = (ROOT / "src/text/dialoguepage.cpp").read_text()
        self.assertIn("VoicePlaybackActive = false", page)
        self.assertIn("AutoWaitTime = VoicePlaybackActive ? AutoWaitTime * 2.0f : 0.0f", page)
        self.assertIn("if (AdvanceMethod == AdvanceMethodType::AutoForwardSyncVoice)", page)

    def test_mesmain_uses_current_pages_voice_state(self):
        vm = (ROOT / "src/vm/inst_dialogue.cpp").read_text()
        self.assertGreaterEqual(vm.count("currentPage.VoicePlaybackActive"), 2)

    def test_heartbeat_reports_page_state_and_advance_method(self):
        vm = (ROOT / "src/vm/vm.cpp").read_text()
        self.assertIn("pageState={:d} advanceMethod={:d} voiceActive={:d}", vm)
        self.assertIn("DialoguePages[0].GetState()", vm)
        self.assertIn("DialoguePages[0].AdvanceMethod", vm)


if __name__ == "__main__":
    unittest.main()
