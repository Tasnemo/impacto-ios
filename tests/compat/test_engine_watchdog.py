"""Static checks for the main-loop freeze watchdog and bounded audio fill."""

from pathlib import Path
import unittest


ROOT = Path(__file__).parents[2]


class EngineWatchdogTest(unittest.TestCase):
    def test_watchdog_is_joinable_and_has_required_phases(self):
        header = (ROOT / "src/watchdog.h").read_text()
        source = (ROOT / "src/watchdog.cpp").read_text()
        game = (ROOT / "src/game.cpp").read_text()
        for phase in ("VmUpdate", "DialogueVoiceOpen", "DialogueAudioCreate",
                      "DialogueAudioPlay", "AudioUpdate", "AudioChannelUpdate",
                      "AudioBufferFill", "Render", "WindowSwap"):
            self.assertIn(phase, header)
        self.assertIn("std::thread WatchdogThread", source)
        self.assertIn("WatchdogThread.join()", source)
        self.assertIn("main loop stalled seconds=", source)
        self.assertIn("Watchdog::Tick()", game)
        self.assertIn("Watchdog::Start()", game)
        self.assertIn("Watchdog::Stop()", game)

    def test_audio_fill_breaks_when_decoder_makes_no_progress(self):
        channel = (ROOT / "src/audio/openal/openalaudiochannel.cpp").read_text()
        self.assertIn("if (!QueueBuffer(firstFreeIndex)) break;", channel)
        self.assertIn("if (samplesRead == 0) return false;", channel)
        self.assertIn("Stream->DecodeError", channel)


if __name__ == "__main__":
    unittest.main()
