# PLAN — Thread 09: iOS rendering (Medium)

Branch: `thread-09-ios-rendering` (from `phase-04-ios-build`, Thread 08 head `f2b0cd75`, iOS CI green).
Read first: `workme.md` sections 4 and 16, `docs/handoff.md` ("Next Thread" + continuation prompt),
`docs/ios-build.md`, `docs/ios-transition.md`, `docs/threads/08-ios-build.md`.

Thread gate: the existing GLES3 renderer draws an asset-free synthetic scene in the iOS build
(simulator on the macOS runner if possible), the DXT5→RGBA CPU decode path is measured, and the
cost of a Metal fallback is documented. **No Metal rewrite** unless something is shown to block.

Two builders work in parallel on separate files. Stay inside your own task's files.

---

## Task A: iOS Simulator build + synthetic scene (worktree `../impacto-ios-a`, branch `agent-a`)

1. **Simulator target**: add a vcpkg triplet `triplets/arm64-ios-simulator.cmake` (static, `iphonesimulator`
   sysroot, iOS 15.0), a `ci-release-ios-sim` configure/build preset in `CMakePresets.json`, and whatever
   `IMPACTO_IOS` CMake branches the simulator SDK needs. Don't break `ci-release-ios`.
2. **Synthetic scene**: an asset-free way to make the engine draw a known scene with the existing
   OpenGL/GLES renderer: solid clear colour, a few coloured quads, one small generated RGBA texture.
   Use an environment variable or launch argument, so normal startup doesn't change. Look for an
   existing launcher/probe path first and reuse it instead of adding a new one. The scene logs a clear
   success line (GL vendor/renderer/version, GLSL version, frame count) to the existing log.
   Guard everything with `IMPACTO_IOS` or a generic define. Desktop behaviour must not change.
3. **CI**: add a simulator job to `.github/workflows/desktop-ios.yml` (macos-15). It builds the simulator
   app, boots an iPhone simulator (`xcrun simctl`), installs and launches the app in synthetic-scene mode,
   waits, takes `simctl io booted screenshot`, gets the log from the app container, and uploads the
   screenshot and log as an artifact. It fails if the success line is missing. Add `thread-09-ios-rendering`
   to the workflow's push branches. Keep the existing device job unchanged.
4. **Tests**: new `tests/compat/test_ios_simulator_config.py` (asset-free; pins the triplet, preset, workflow
   job and the synthetic-scene switch).

Owns: `triplets/arm64-ios-simulator.cmake`, `CMakePresets.json`, `CMakeLists.txt`, `ios/`,
`.github/workflows/desktop-ios.yml`, `src/renderer/**`, `src/main.cpp` (only if needed),
`tests/compat/test_ios_simulator_config.py`.

## Task B: DXT5/BC3 decode measurement + Metal fallback cost (worktree `../impacto-ios-b`, branch `agent-b`)

1. **Find out how textures upload today**: trace how a DDS/DXT5 sheet reaches GL (`src/texture/ddsloader.cpp`,
   `s3tc.cpp`, `bcdecode.cpp`, `texture.cpp`, `src/renderer/opengl/renderer.cpp` upload path). Document whether
   GLES builds already CPU-decode BC3 to RGBA, and where the switch happens. Read the renderer, don't edit it.
2. **Make sure iOS decodes on the CPU**: if GLES/iOS would try to upload compressed BC3 (iOS GPUs don't sample
   it), add the CPU-decode fallback for `IMPACTO_IOS` inside `src/texture/` only. Keep the change minimal and
   guarded.
3. **Measure**: add an asset-free C++ benchmark or tool target (generated BC3 blocks, no game data) that
   decodes 1024², 2048² and 4096² sheets. It reports time and peak RGBA bytes (a 4096² sheet is 64 MiB).
   Make it build on Linux (desktop preset) and wire it in so CI or a documented command can run it.
   Add a correctness test: decode known BC3 blocks and compare them byte for byte with expected RGBA.
4. **Docs**: new `docs/ios-rendering.md` covering the texture path on iOS, the measured numbers (fill in from
   your Linux run and say which machine), memory budget for the real Steam sheet sizes listed in the
   profile/fixtures, options (CPU decode at load, cache to disk, ASTC transcode later), and **the cost of a
   Metal fallback**: which renderer files/classes it would replace, a size estimate, risks, and when to choose
   it. Don't touch `docs/handoff.md` or `docs/roadmap.md` (the orchestrator updates those).

Owns: `src/texture/**`, new benchmark/tool files, `tests/compat/test_bc3_decode*.py` (or a C++ test
target), `docs/ios-rendering.md`.

---

## Rules for both
- Keep `python -m unittest discover -s tests/compat` green. Don't break the Linux/Windows desktop
  builds or the existing iOS device build.
- No game assets, dumps, certificates or secrets in commits.
- Commit on your own branch with clear messages. Don't push and don't merge.
- Finish with a short summary: what changed, how you verified it, what could only be verified in macOS CI.
