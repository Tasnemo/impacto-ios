# Handoff: STEINS;GATE (Steam, profile sghd) → iOS via impacto

Updated 2026-12-07. Branch `thread-07d-real-data` (master untouched). Task details and
conventions live in `PLAN.md`; this file is the short state of play. Dated history: [progress-log.md](progress-log.md).

## Progress toward the goal (rough)
| Track | Done | Where it stands |
|---|---|---|
| Windows, real Steam data | ~70% | Boot → title → story through SG01_03 (865 messages, 0 hangs, 0 thermal events). Open: sprites unverified, Phone/Encyclopedia stubs, 6 movies skipped, save/load and config unchecked |
| iOS build (GLES) | ~40% | ARM64 CI build green; never run on a device |
| Metal backend | ~10% | M0 of M0–M8 merged; M1 (shaders) written, but its iOS CI is red |
| Device bring-up | 0% | Needs the user's iPhone/iPad model and a sideload |

## Goal and stages
| Stage | State |
|---|---|
| CI builds: Windows, Linux, iOS ARM64 (GLES) | Green on every merge |
| Steam data: archives, charset, scripts, bg, voices, BGM | Done |
| Boot → title → START → SG00_01 on real data | Done |
| Title screen and menu | Matches Steam (chips verified against the atlas); per-item actions unchecked |
| Dialogue, wrap, voices, audio | Working; 865 messages in one run (2000 steps at 0.7 s), 0 clipped samples |
| Long-run stability | Done: 60 fps cap (`src/main.cpp`), ~1% CPU, 0 thermal events since |
| Backgrounds through SG00_01 | Reload fix (Task Q) and mode-720 fix (Task R) merged; dark frames left are scripted fades |
| **Character sprites** | **Not verified.** No log or check exists yet (see Next 1) |
| End of SG00_01 | **Done**: one run continued through SG01_01 → SG01_02 → SG01_03 (865 messages, no hang, 0 thermal events). Remaining issues: stubs Phone 12, SystemMes 7, Encyclopedia 1; 6 movies skipped |
| Movies (Bink 2), phone, encyclopedia, save/load, config | Stubs or skipped |
| Metal backend (Track 2) | M0 merged (stub, `IMPACTO_RENDERER_METAL`, default OFF); M1 shaders running |
| Real device | Not started. User has an iPhone/iPad only (no Mac); model still unknown |

## Key findings (don't re-learn these)
- **"Freezes" were the laptop sleeping on critical thermal events** (System log Kernel-Power
  88 → 42/107), not the engine. The smoke report now has `system_sleep_events` and
  `thermal_events`. The root heat source was the uncapped render loop (VSync off).
- **Text token 0x14 has a 1-byte argument.** All 24 occurrences in SG00_01 resync to a known
  token after 1 byte.
- **SGHD maps logical bg banks onto reused surfaces.** Reload decisions use the surface's own
  `LoadedBackgroundId` (SGHD only).
- **Unknown bg display modes (e.g. 720)** now keep the regular transform instead of zero
  bounds.
- **Title chips:** START/LOAD/EXTRA/CONFIG rows at y 1/50/100/149 and HELP beside START.
  Dark text means normal; white text means selected.

## Stopped by the user on 2026-12-07 (unmerged, pushed)
- **agent-a `861bfd22`: Task V** (character sprite diagnostics). Logging is added; the real-data run has not been done. Resume: wait for CI on agent-a, run 600 steps, report the counts per PLAN.md Task V.
- **agent-b `ab1e5914`: Metal M1** (shaders; 8 commits, the last being 'Give Metal shader entry points unique names'). The CI state is unknown. Resume: check CI on agent-b, read the diff stat, run one Codex review, then merge.
- Neither is merged into thread-07d-real-data. All codex builder processes are stopped.

## CI on the stopped branches (checked 2026-12-07)
- agent-a `861bfd22` (Task V): Desktop Windows **success**. Next: go straight to the real-data
  run (600 steps). Worktree `../impacto-ios-a`.
- agent-b `ab1e5914` (Metal M1): iOS ARM64 **failure**. Next: read the failing step's
  annotations and fix the iOS build before any review or merge. Worktree `../impacto-ios-b`.
- Pick-up procedure for both:
  1. Read the report (`scratchpad/impacto-ios-a.md` / `-b.md`) and `git diff --stat`.
  2. Run one Codex review.
  3. Merge, and check CI is green.

## Next
1. **Character sprite check (new task):**
   - Add change-only Debug logs, numbers only, for CHAload/CHAswap/CHArelease (slot, id,
     surface, texture, success) and per-frame chara draw (slot, texture, alpha, bounds).
   - In a real run: count loads vs draws. Also measure the change in screenshot brightness in
     the centre column versus the background-only frame.
2. Task T is done (SG01_03 reached). Next is Task U: the
   Phone/Encyclopedia stubs (Task U).
3. Metal M2 (window, drawable, first clear) → M8 (input and polish). The table is in the plan
   file, and the device model sets Metal 3 vs 4.
4. Device bring-up: sideloading the CI .ipa and copying data in via the Files app. The user
   does the Apple ID steps.
5. REA (reverse-engineer-anything): the user has not installed it yet. The setup command is
   `npx -y rea-agents@latest setup`, run by the user. Decompiling the Steam exe needs the
   user's OK every time.

## Rules that stay in force
- Claude orchestrates: builders (cxa = GPT #1, cxb = GPT #2) do the code, runs and CI
  watching. There is one Codex review per change.
- No game text, images or file contents in commits, prompts or logs. Numbers only.
- Smoke runs are silent (`-Audio Capture`).
- The token is the user env var `IMPACTO_GH_TOKEN`. Read it with
  `[Environment]::GetEnvironmentVariable(...,'User')` and never print it.
- Commit only when `python -m unittest discover -s tests/compat` passes.
- Leave `sghd-census.txt` and `sghd-context.txt` untouched.

---

# Earlier handoff notes (rounds 6–10)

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
