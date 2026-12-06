"""Static, asset-free checks for the iOS Simulator smoke-test path."""

import json
import re
import unittest
from pathlib import Path


REPO = Path(__file__).resolve().parents[2]
PRESETS = json.loads((REPO / "CMakePresets.json").read_text())
TRIPLET = (REPO / "triplets/arm64-ios-simulator.cmake").read_text()
CMAKE = (REPO / "CMakeLists.txt").read_text()
WORKFLOW = (REPO / ".github/workflows/desktop-ios.yml").read_text()
SCENE = (REPO / "src/renderer/synthetic_scene.cpp").read_text()


class IosSimulatorConfig(unittest.TestCase):
    def test_triplet_pins_arm64_simulator_and_minimum_os(self):
        self.assertRegex(TRIPLET, r"set\(VCPKG_TARGET_ARCHITECTURE arm64\)")
        self.assertRegex(TRIPLET, r"set\(VCPKG_LIBRARY_LINKAGE static\)")
        self.assertRegex(TRIPLET, r"set\(VCPKG_OSX_SYSROOT iphonesimulator\)")
        self.assertRegex(TRIPLET, r'set\(VCPKG_OSX_DEPLOYMENT_TARGET "15\.0"\)')

    def test_simulator_preset_uses_triplet_and_sysroot(self):
        configure = next(p for p in PRESETS["configurePresets"]
                         if p["name"] == "ci-release-ios-sim")
        variables = configure["cacheVariables"]
        self.assertEqual(variables["CMAKE_SYSTEM_NAME"], "iOS")
        self.assertEqual(variables["CMAKE_OSX_SYSROOT"], "iphonesimulator")
        self.assertEqual(variables["CMAKE_OSX_ARCHITECTURES"], "arm64")
        self.assertEqual(variables["VCPKG_TARGET_TRIPLET"],
                         "arm64-ios-simulator")
        self.assertEqual(variables["VCPKG_MANIFEST_DIR"], "${sourceDir}/ios")

        build = next(p for p in PRESETS["buildPresets"]
                     if p["name"] == "ci-release-ios-sim")
        self.assertEqual(build["configurePreset"], "ci-release-ios-sim")
        self.assertEqual(build["targets"], ["install"])

    def test_cmake_keeps_ios_guard_and_simulator_bundle_support(self):
        self.assertIn("set(IMPACTO_IOS ON)", CMAKE)
        # CMake resolves the SDK name to .../iPhoneSimulator.sdk: the platform
        # check must be case-insensitive or the simulator bundle claims iPhoneOS.
        self.assertIn("string(TOLOWER \"${CMAKE_OSX_SYSROOT};${_CMAKE_OSX_SYSROOT_PATH}\"", CMAKE)
        self.assertIn("MATCHES \"iphonesimulator\"", CMAKE)
        self.assertNotIn("CMAKE_OSX_SYSROOT MATCHES \"simulator\"", CMAKE)
        # the installed simulator bundle is sealed ad hoc after assets are copied
        self.assertIn("codesign --force --sign - --timestamp=none", CMAKE)
        self.assertIn("src/renderer/synthetic_scene.cpp", CMAKE)

    def test_workflow_builds_launches_and_checks_the_scene(self):
        self.assertIn("thread-09-ios-rendering", WORKFLOW)
        self.assertIn("runs-on: macos-15", WORKFLOW)
        self.assertIn("cmake --preset ci-release-ios-sim", WORKFLOW)
        self.assertIn("cmake --build --preset ci-release-ios-sim", WORKFLOW)
        self.assertIn("simctl bootstatus", WORKFLOW)
        self.assertIn("simctl io", WORKFLOW)
        self.assertIn("IMPACTO_IOS_SYNTHETIC_SCENE", WORKFLOW)
        self.assertIn("IOS_SYNTHETIC_SCENE_SUCCESS", WORKFLOW)

    def test_scene_is_ios_guarded_and_asset_free(self):
        self.assertIn("#ifdef IMPACTO_IOS", SCENE)
        self.assertIn("SubmitTexture", SCENE)
        self.assertIn("DrawQuad", SCENE)
        self.assertIn("IOS_SYNTHETIC_SCENE_SUCCESS", SCENE)
        self.assertNotIn("resources/", SCENE)


if __name__ == "__main__":
    unittest.main()
