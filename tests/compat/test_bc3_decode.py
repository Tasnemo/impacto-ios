import os
import pathlib
import subprocess
import unittest


REPO = pathlib.Path(__file__).resolve().parents[2]


class Bc3DecodeSourceContract(unittest.TestCase):
    def test_dds_path_is_cpu_rgba_before_renderer_upload(self):
        dds = (REPO / "src" / "texture" / "ddsloader.cpp").read_text()
        renderer = (REPO / "src" / "renderer" / "opengl" / "renderer.cpp").read_text()
        self.assertIn("squish::DecompressImage", dds)
        self.assertIn("texFmt = TexFmt_RGBA", dds)
        self.assertIn("glTexImage2D", renderer)
        self.assertNotIn("glCompressedTexImage2D", renderer)

    def test_benchmark_has_all_required_sizes_and_self_test(self):
        source = (REPO / "tools" / "bc3_decode_benchmark.cpp").read_text()
        for size in ("1024", "2048", "4096"):
            self.assertIn(size, source)
        self.assertIn('"--self-test"', source)
        self.assertIn("peak_working_bytes", source)

    @unittest.skipUnless(os.environ.get("IMPACTO_BC3_BENCH_BIN"),
                         "set IMPACTO_BC3_BENCH_BIN to run the compiled benchmark")
    def test_compiled_correctness_self_test(self):
        result = subprocess.run(
            [os.environ["IMPACTO_BC3_BENCH_BIN"], "--self-test"],
            check=False, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("passed", result.stdout)


if __name__ == "__main__":
    unittest.main()
