# Thread 09: iOS rendering (Medium)

Branch: `thread-09-ios-rendering`, 2026-12-05/06. It starts from `phase-04-ios-build` (Thread 08 head
`f2b0cd75`). The work was split between two parallel Codex builders: Task A was the simulator build
and a synthetic scene, Task B was texture decoding and the cost of a Metal fallback. The
orchestrator merged both after one review pass.

Gate (`workme.md` 16): the existing GLES3 renderer draws an asset-free synthetic scene in the iOS
build, the DXT5 decode path is measured, and the cost of a Metal fallback is documented.

**Result: partially met.** The scene code compiles and links into the arm64 **device** app in CI.
Drawing it has not been observed: the simulator launch is parked (below), and nothing has run on a
phone yet. Texture path, measurements and Metal cost: done ([ios-rendering.md](../ios-rendering.md)).

## What was built

| Piece | Detail |
|---|---|
| Synthetic scene | `src/renderer/synthetic_scene.{h,cpp}` (iOS only). It draws a clear colour, three coloured quads and a generated 4×4 RGBA texture with the existing renderer API, and logs `IOS_SYNTHETIC_SCENE_GL` / `IOS_SYNTHETIC_SCENE_SUCCESS` with the GL vendor, renderer, version and GLSL version. It is enabled by the environment variable `IMPACTO_IOS_SYNTHETIC_SCENE`, read in `src/game.cpp` (`Init`, `LauncherRender`). Normal startup is unchanged. |
| Simulator target | `triplets/arm64-ios-simulator.cmake`, the `ci-release-ios-sim` preset, and the CMake bundle platform taken from the sysroot. The sysroot match is case-insensitive because CMake resolves `iphonesimulator` to `…/iPhoneSimulator.sdk`. The installed simulator bundle is sealed ad hoc at install time. |
| CI | A `simulator` job in `desktop-ios.yml`. It boots a preinstalled iPhone of the newest runtime by UDID, installs and launches the app, takes a screenshot, collects the log, and reports every failure as a check annotation. The device job now asserts `CFBundleIdentifier` and `CFBundleSupportedPlatforms`. |
| Texture path | DDS/DXT5 is already decoded to RGBA on the CPU by `squish` (`src/texture/ddsloader.cpp`) before `glTexImage2D`, and there is no compressed upload. iOS therefore needs no BC3 code. |
| Benchmark | `tools/bc3_decode_benchmark.cpp`. It is opt-in (`-DIMPACTO_BUILD_BC3_BENCHMARK=ON`, host builds only) and measures the same `squish::DecompressImage(kDxt5)` call the loader uses, plus a byte-exact self-test. |
| Docs | [ios-rendering.md](../ios-rendering.md): the texture path, measurements, memory budget (all system sheets ≈ 551 MiB RGBA; `PACG.DDS` alone 64 MiB), options, and the Metal fallback cost. |
| Tests | `tests/compat/test_ios_simulator_config.py` and `test_bc3_decode.py`. The suite runs 191 tests, OK (38 runtime probes skipped). |

## CI fixes made along the way

- The synthetic scene had been written against the wrong API: `DrawQuad`/`DrawSprite` need a
  `CornersQuad`, so the calls now pass an explicit `RectF(...)`. Builders on Windows cannot compile
  for iOS, so only CI caught this.
- **Windows** is now pinned to `windows-2022`. `windows-2025` moved to Visual Studio 18, whose
  preprocessor breaks `dav1d` at the pinned vcpkg baseline (`__has_include_next is not defined`).
  This would have hit every branch.
- Desktop Linux/Windows workflows now also run on this branch.
- The BC3 benchmark is opt-in. As first written it compiled into every platform build with warnings
  as errors.

## Simulator (parked)

The app **builds** for `arm64-iphonesimulator`. Installing it failed in sequence with:
1. "Missing bundle ID", although `CFBundleIdentifier` was correct. The bundle was really built as
   `iPhoneOS`, because the sysroot check was case-sensitive (fixed).
2. The bundle carried only the linker's ad-hoc signature: `Info.plist=not bound`, no sealed resources.
3. After the fix, the install-time `codesign --force --sign -` of the bundle **fails**. Only
   `FATAL codesign of …` reached the annotations, so the codesign error text itself is still unknown.

It was stopped after three fix attempts, as planned, so it would not become a tangent. The job stays
in CI with `continue-on-error: true`. Next step if picked up: annotate codesign's full output (the
message wraps over several log lines). Suspects: a bundle layout codesign rejects, or a
case-insensitive `resources/` vs `Resources` clash.

## Status split

- **CI-verified:** device app compiles and links with the synthetic scene. Linux and Windows desktop
  are green.
- **Measured (x86-64 laptop, not iPhone):** squish DXT5 decode takes 3.2 / 13.6 / 54.9 ms for
  1024² / 2048² / 4096².
- **Not verified:** the GLES context and the scene actually drawing (simulator or device), and any
  timing on iPhone.

## Apple-silicon direction (input to Threads 09B/10)

Today the app is native arm64, but the GPU is not used well. Rendering goes through deprecated
OpenGL ES 3.0, and every sheet is decoded to RGBA on the CPU. Before a 2,000–3,500 line Metal
backend:
1. Try impacto's **existing Vulkan renderer on MoltenVK**: Metal underneath, with little new
   renderer code.
2. Keep textures compressed on the GPU: check `MTLDevice.supportsBCTextureCompression` on the
   target iPhone, or transcode to ASTC.
3. Decide with measurements from the owner's iPhone, not desktop numbers.
