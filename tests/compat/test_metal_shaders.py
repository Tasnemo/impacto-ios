"""Static contracts for the asset-free Metal shader build pipeline."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MetalShaderPipelineContract(unittest.TestCase):
    def test_cmake_shader_inventory_matches_source_tree(self):
        shaders = sorted((ROOT / "src/shaders/vulkan").glob("*.glsl"))
        cmake = (ROOT / "cmake/metal_shaders.cmake").read_text(encoding="utf-8")
        self.assertEqual(len(shaders), 24)
        self.assertIn('"${CMAKE_SOURCE_DIR}/src/shaders/vulkan/*.glsl"', cmake)
        self.assertIn("list(SORT IMPACTO_METAL_GLSL)", cmake)
        self.assertIn("list(LENGTH IMPACTO_METAL_GLSL IMPACTO_METAL_SHADER_COUNT)", cmake)

    def test_converter_and_metal_flags_are_pinned_in_pipeline(self):
        cmake = (ROOT / "cmake/metal_shaders.cmake").read_text(encoding="utf-8")
        self.assertIn("-V --target-env vulkan1.2", cmake)
        self.assertIn("--msl", cmake)
        self.assertIn("--msl-version 20400", cmake)
        self.assertIn("--msl-ios", cmake)
        self.assertIn("--rename-entry-point main", cmake)
        self.assertIn('"${IMPACTO_METAL_SDK}" metal', cmake)
        self.assertIn('"${IMPACTO_METAL_SDK}" metallib', cmake)
        manifest = (ROOT / "ios/vcpkg.json").read_text(encoding="utf-8")
        self.assertIn('"name": "glslang", "features": ["tools"], "host": true', manifest)
        self.assertIn('"name": "spirv-cross", "host": true', manifest)

    def test_generated_bindings_and_bundle_are_wired(self):
        cmake = (ROOT / "cmake/metal_shaders.cmake").read_text(encoding="utf-8")
        root_cmake = (ROOT / "CMakeLists.txt").read_text(encoding="utf-8")
        renderer = (ROOT / "src/renderer/metal/renderer.cpp").read_text(encoding="utf-8")
        workflow = (ROOT / ".github/workflows/desktop-ios.yml").read_text(encoding="utf-8")
        self.assertIn("ShaderBinding", cmake)
        self.assertIn("impacto_metal_shader_bindings.h", renderer)
        self.assertIn('install(FILES "${IMPACTO_METALLIB}" DESTINATION "Impacto.app")', root_cmake)
        self.assertIn('grep -q "MetalShaders functions=24"', workflow)
        self.assertRegex(renderer, r'MetalShaders functions=')


if __name__ == "__main__":
    unittest.main()
