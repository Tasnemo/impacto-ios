# iOS texture path and renderer cost

## Current DXT5/BC3 path

The DDS loader is already a CPU decoder. `src/texture/ddsloader.cpp` reads the
compressed DXT1–DXT5 payload into a temporary buffer and calls
`squish::DecompressImage`; compressed DDS textures are always stored in
`Texture::Buffer` as RGBA. `Texture::Submit` then calls the renderer with
`TexFmt_RGBA`, and `src/renderer/opengl/renderer.cpp` uses `glTexImage2D`.
There is no `glCompressedTexImage2D` path. Therefore GLES/iOS does not attempt
to sample BC3, and no `IMPACTO_IOS`-specific decode branch is necessary.

The standalone `impacto_bc3_benchmark` target exercises the same vendored
Squish decoder used by the DDS loader (`squish::DecompressImage` with
`squish::kDxt5`) with generated blocks and has a byte-for-byte self-test:

```sh
cmake -B <build-dir> -DIMPACTO_BUILD_BC3_BENCHMARK=ON   # opt-in, host builds only
cmake --build <build-dir> --target impacto_bc3_benchmark
./impacto_bc3_benchmark --self-test
./impacto_bc3_benchmark
```

The benchmark retains the compressed input and the decoded output, so
`peak_working_bytes` is the conservative sum of both allocations. It does not
load game data.

## Measurements

Measured on the development Windows machine (HP OmniBook Ultra Laptop
14-fd0xxx, AMD Ryzen AI 9 365 with Radeon 880M; MSYS2 UCRT64 `g++` 15.2.0,
`-O3`, December 2026; one Squish decode per size):

| Sheet | Decode time | RGBA output | Compressed input | Peak working set modeled by tool |
|---|---:|---:|---:|---:|
| 1024×1024 | 3.242 ms | 4.0 MiB | 1.0 MiB | 5.0 MiB |
| 2048×2048 | 13.610 ms | 16.0 MiB | 4.0 MiB | 20.0 MiB |
| 4096×4096 | 54.945 ms | 64.0 MiB | 16.0 MiB | 80.0 MiB |

These are CPU measurements, not iPhone measurements; the macOS/iOS CI job is
still required for device/simulator timing. The self-test passed before each
measurement run.

The committed SGHD evidence lists all system sheets as DXT5 with no mipmaps.
The largest is `PACG.DDS` at 4096×4096 (64 MiB RGBA); `PWCG.DDS` is 4096×2048
(32 MiB). Decoding every listed system sheet at once would require about
551.1 MiB of RGBA storage, so sheets should be loaded and released according
to renderer lifetime rather than eagerly retained. Individual phone and menu
sheets are commonly 3072×1536 (18 MiB RGBA); full-screen masks are 1920×1080
(7.9 MiB).

## Options

* CPU decode at load is the current behavior and the lowest-risk option. It
  works on GLES, costs one RGBA allocation plus the compressed input while
  loading, and avoids relying on optional GPU BC extensions.
* A disk cache could store the decoded RGBA result after the first load. It
  trades storage and cache invalidation/versioning complexity for faster later
  startup; it should be keyed by source bytes, dimensions, and decoder format.
* An ASTC transcode path could reduce GPU memory on supported iOS devices, but
  it adds a transcoder, format-quality policy, and device capability branches.
  It is a later optimization, not required for correctness.

## Cost of a Metal fallback

A Metal fallback would be a renderer backend, not a texture-loader fix. It
would replace or parallel the OpenGL implementation in:

* `src/renderer/opengl/renderer.{h,cpp}` (`OpenGL::Renderer`, texture upload,
  render targets, batching, blur, and readback);
* `src/renderer/opengl/window.{h,cpp}` (context/swapchain and drawable
  lifecycle); and
* `src/renderer/opengl/shader.{h,cpp}` plus the OpenGL YUV/NV12 frame helpers.

The new backend would implement the `BaseRenderer` contract in
`src/renderer/renderer.h`, preserve the existing sprite/3D/UI callers, and
add an iOS `CAMetalLayer`/drawable lifecycle. The current OpenGL renderer is
roughly 1,400 lines of renderer code, 840 lines of shader definitions and 370
lines of window code, before the frame-helper and pipeline code. A realistic
first fallback is therefore approximately 2,000–3,500 new or substantially
rewritten lines, plus shader conversion and simulator/device validation.

Risks include coordinate/origin differences, premultiplied-alpha and blend
mode mismatches, render-target/blur parity, shader precision differences,
video conversion, drawable-resize races, and regressions in readback. It also
creates two rendering backends to maintain. Choose it only if a physical iOS
GPU or a future iOS SDK proves that the GLES path cannot create a usable
context, cannot meet frame-time targets after profiling, or lacks a required
feature. The current BC3 evidence does not justify a Metal rewrite: decoding
already happens before GLES upload, and the measured fallback cost is bounded
by the documented RGBA memory budget.
