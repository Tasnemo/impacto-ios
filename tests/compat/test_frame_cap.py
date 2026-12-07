"""The native game loop must be frame-capped: VSync is off, and an uncapped
loop kept the test laptop's CPU/GPU fully busy until it hit critical thermal
events and slept (round 16)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class FrameCap(unittest.TestCase):
    def test_game_and_launcher_loops_wait_for_next_frame(self):
        main = (ROOT / "src/main.cpp").read_text(encoding="utf-8")
        self.assertIn("static constexpr uint64_t FrameCapFps = 60;", main)
        self.assertIn("SDL_DelayPrecise(remainingNs);", main)
        for loop in ("void GameLoop() {", "void LauncherLoop() {"):
            body = main[main.index(loop):]
            body = body[:body.index("\n}\n")]
            self.assertIn("WaitForNextFrame(frameStart);", body, loop)

    def test_cap_is_native_only(self):
        # Emscripten is paced by requestAnimationFrame; blocking there would
        # stall the browser's main thread.
        main = (ROOT / "src/main.cpp").read_text(encoding="utf-8")
        cap = main[:main.index("void GameLoop() {")]
        self.assertTrue(re.search(r"#ifndef EMSCRIPTEN\s*\n// VSync is off", cap))


if __name__ == "__main__":
    unittest.main()
