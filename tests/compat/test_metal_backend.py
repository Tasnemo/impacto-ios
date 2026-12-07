"""Static contract tests for the asset-free native Metal stub backend."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MetalBackendContract(unittest.TestCase):
    def test_option_and_ios_configuration(self):
        cmake = (ROOT / "CMakeLists.txt").read_text(encoding="utf-8")
        self.assertIn('option(IMPACTO_RENDERER_METAL', cmake)
        self.assertIn(
            'option(IMPACTO_RENDERER_METAL "Build the native Metal renderer (iOS only)" OFF)',
            cmake,
        )
        self.assertNotIn('set(IMPACTO_RENDERER_METAL ON CACHE BOOL', cmake)
        self.assertIn('GIT_TAG 9b4029d993648571595451f3b965c7c438fb7dc4', cmake)

    def test_all_renderer_virtuals_are_overridden(self):
        interface = (ROOT / "src/renderer/renderer.h").read_text(encoding="utf-8")
        header = (ROOT / "src/renderer/metal/renderer.h").read_text(encoding="utf-8")
        virtuals = re.findall(r"virtual\s+(?:[^{;]+?)\s+(\w+)\s*\([^;]*\)\s*=\s*0", interface, re.S)
        for name in virtuals:
            self.assertRegex(header, rf"\b{name}\s*\([^;]*\)\s*override", name)
        self.assertGreaterEqual(len(virtuals), 30)

    def test_ci_builds_device_and_simulator_with_metal(self):
        workflow = (ROOT / ".github/workflows/desktop-ios.yml").read_text(encoding="utf-8")
        self.assertIn("ci-release-ios", workflow)
        self.assertIn("ci-release-ios-sim", workflow)
        self.assertIn("IMPACTO_RENDERER_METAL=ON", workflow)

    def test_sdl_metal_view_and_frame_pool_are_present(self):
        window = (ROOT / "src/renderer/metal/window.cpp").read_text(encoding="utf-8")
        renderer = (ROOT / "src/renderer/metal/renderer.cpp").read_text(encoding="utf-8")
        self.assertIn("SDL_Metal_CreateView", window)
        self.assertIn("NS::AutoreleasePool::alloc", renderer)
        self.assertIn("NS::TransferPtr", renderer)


if __name__ == "__main__":
    unittest.main()
