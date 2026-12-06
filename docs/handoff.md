# Project Handoff

## Current Milestone
Thread 09, iOS rendering (Medium), branch `thread-09-ios-rendering` (from
`phase-04-ios-build`). **Partially met:** an asset-free GLES synthetic scene
links into the arm64 device app. The DXT5 texture path was traced and measured,
and the cost of a Metal fallback is documented. The scene has **not been seen
drawing**: the simulator launch is parked and no phone run has happened yet.
Report: [threads/09-ios-rendering.md](threads/09-ios-rendering.md). Texture
and renderer details: [ios-rendering.md](ios-rendering.md).
Previous milestone: Thread 08 native iOS build
([threads/08-ios-build.md](threads/08-ios-build.md)).

## Repository State
- `Tasnemo/impacto-ios`. `master` = Thread 07b head. Threads 07c and 08 are on
  `phase-04-ios-build`, Thread 09 on `thread-09-ios-rendering`. None of them is merged
  into `master`.
- New in Thread 09: `src/renderer/synthetic_scene.{h,cpp}`,
  `triplets/arm64-ios-simulator.cmake`, the `ci-release-ios-sim` preset,
  `tools/bc3_decode_benchmark.cpp` (opt-in), `docs/ios-rendering.md`, and two
  `tests/compat` files.
- CI: Windows is pinned to `windows-2022`, because `windows-2025`'s VS 18 breaks
  dav1d at the vcpkg baseline. Desktop workflows also run on this branch. The iOS
  `simulator` job has `continue-on-error: true` while it is parked.
- No commercial assets, dumps, certificates or secrets are committed.

## Verification
- `python -m unittest discover -s tests/compat`: 191 tests OK (38 runtime
  probes skipped).
- CI on the Thread 09 head: Desktop Linux ✅, Desktop Windows ✅, iOS device
  build ✅ (bundle identifier and platform now asserted). iOS simulator: builds;
  sealing/installing the bundle fails (parked, see report).
- squish DXT5 decode on an x86-64 laptop: 3.2 / 13.6 / 54.9 ms for
  1024² / 2048² / 4096². iPhone timing is not measured.

## Windows round 6

Round 6 reached `SG00_01.SCX`: the background, dialogue box and wait icon
render, lines advance on Enter, and dialogue text is invisible. The run lasted
about 60 seconds without a crash or hang. The title has no artwork and opening
movies are skipped (Bink 2). `sysse` is aliased to `se.mpk`; mode 720 retains
the documented fallback; saves remain variables-only because `SW_MAINTHDP`
reads 0 while the story runs on thread 26. See
[threads/07c-title-menu.md](threads/07c-title-menu.md#round-6-real-steam-data).

## Windows rounds 8–10

Round 8 (`63bd628d`) showed the 67-glyph message wrapping by a forced
mid-word split. Round 9 (`a78a21c1`) found that runtime `SetNGmoji` flags made
space glyph 63 appear as `WordEndingPunct`, so Impacto found no break point.
The fixes in `c63a23e1` and `11d54452` make spaces valid break points while
dropping leading spaces and avoiding a closing quote at line start. Round 10
(`11d54452`) verified word-boundary wrapping at width 1434 against `maxWidth`
1527. The smoke tool's `-Audio Capture` mode is default; real-data runs
reported peak ~0.52, 0 clipped samples, and matching capture/run lengths.

Real-data rounds no longer require the owner to download anything. Claude
fetches CI artifacts headlessly with a read-only token held in a user
environment variable; the variable name, value, and other secret details are
not documented here.

## Owner actions (in order of value)
1. **First draw on the iPhone.** On a Mac with Xcode 16+
   ([ios-build.md](ios-build.md)): download the `impacto-ios-arm64-<sha>`
   artifact of the latest "iOS ARM64" run, re-sign it, and install it
   (`codesign` + `xcrun devicectl device install app`, or Sideloadly/AltStore).
   Launch it once normally: expected result is the asset-free launcher and no crash.
   Then launch it with the environment variable `IMPACTO_IOS_SYNTHETIC_SCENE=1`,
   for example `xcrun devicectl device process launch --environment-variables
   '{"IMPACTO_IOS_SYNTHETIC_SCENE":"1"}' <device> com.committeeofzero.impacto`.
   Expected result: a dark blue screen with red, green and blue boxes and a small
   checkerboard. Share a screenshot and the `IOS_SYNTHETIC_SCENE_*` lines from
   `Application Support/Committee of Zero/Impacto/Impacto_Log.txt`
   (Xcode → Devices → Download Container).
No game data is needed for step 2.

## Architectural Decisions
ADR-007…010 unchanged. Threads 07–08 are as recorded in their reports. Thread 09:
- Keep CPU DXT5 decoding (squish) on iOS for now.
- Before writing any Metal backend, try the existing Vulkan renderer on MoltenVK.
- Keep textures compressed on the GPU (BC if the device supports it, otherwise ASTC),
  decided from iPhone measurements.
- Simulator CI is evidence, not a gate.

## Next Thread
Thread 09B/10 (Medium): the Apple-silicon renderer and texture path. Its inputs are
the owner's iPhone results from step 2 and [ios-rendering.md](ios-rendering.md).
In parallel, a short follow-up applies Windows round 6 once it is reported. Optionally,
un-park the simulator: annotate codesign's full error first.

### Continuation prompt
> Read `workme.md` (sections 4, 16, 17), `docs/handoff.md`, `docs/roadmap.md`,
> `docs/ios-rendering.md` and `docs/threads/09-ios-rendering.md`. Start from
> `thread-09-ios-rendering`. Using the owner's iPhone screenshot and log from
> the synthetic scene: if GLES draws correctly, measure frame time and texture
> memory on device; then prototype the existing Vulkan renderer on MoltenVK
> and check `MTLDevice.supportsBCTextureCompression` / ASTC so sheets stay
> compressed on the GPU. No Metal rewrite without a demonstrated blocker.
> Keep Linux/Windows/iOS device CI and `tests/compat` green. Commit, push,
> update handoff.

## CI
Thread 09 runs: <https://github.com/Tasnemo/impacto-ios/actions?query=branch%3Athread-09-ios-rendering>.
Failures are read from the check annotations, which need no admin rights. Job logs
and artifacts need a signed-in owner.
