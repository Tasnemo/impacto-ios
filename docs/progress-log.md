# Progress log: STEINS;GATE (sghd) → iOS

One line per round or milestone. Numbers only: no game text, images or logs.
Append new entries at the bottom. The current state is in [handoff.md](handoff.md).

| Date | Branch / commit | Entry |
|---|---|---|
| before 2026-12 | `phase-04-ios-build` | Thread 08: native iOS ARM64 build in CI |
| before 2026-12 | `thread-09-ios-rendering` | Thread 09: asset-free GLES synthetic scene links. DXT5 decode measured at 3.2 / 13.6 / 54.9 ms (1024² / 2048² / 4096², x86-64) |
| before 2026-12 | `thread-07d-real-data` | Round 6: reaches SG00_01 on real data; dialogue text invisible; ~60 s with no crash |
| before 2026-12 | `63bd628d` → `11d54452` | Rounds 8–10: glyph-63 break fix; word wrap verified at width 1434 of 1527; audio peak ~0.52, 0 clipped |
| 2026-12 | `thread-07d-real-data` | "Freezes" traced to laptop thermal sleep (Kernel-Power 88 → 42/107). 60 fps cap added; ~1% CPU and 0 thermal events since |
| 2026-12 | `thread-07d-real-data` | Log flush per line and a thread-safe file log |
| 2026-12 | `thread-07d-real-data` | Title menu chips matched to the atlas (5 items, normal and selected) |
| 2026-12 | Task Q | Bg reload on reused SGHD surfaces fixed (`LoadedBackgroundId`) |
| 2026-12 | Task R | Unknown bg display mode 720 keeps the regular transform (no more black frame) |
| 2026-12 | Task S | Text token 0x14 takes 1 byte (24/24 occurrences resync) |
| 2026-12 | Task T | One run reached SG01_03: 865 messages, 2000 steps at 0.7 s, 0 hangs, 0 thermal events |
| 2026-12 | Metal M0 | Stub Metal backend merged (`IMPACTO_RENDERER_METAL`, default OFF) |
| 2026-12-07 | agent-a `861bfd22` | Task V sprite logging pushed, unmerged; Windows CI success; no real-data run yet |
| 2026-12-07 | agent-b `ab1e5914` | Metal M1 shaders pushed, unmerged (8 commits); iOS ARM64 CI failure |
| 2026-12-07 | `thread-07d-real-data` | Builders stopped by the user; handoff written |
