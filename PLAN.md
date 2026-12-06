# PLAN — Thread 07d: follow-ups from Windows round 6 (real Steam data)

Branch `thread-07d-real-data` (from `thread-09-ios-rendering`). Read `docs/handoff.md` and
`docs/threads/07c-title-menu.md` first.

## What round 6 showed (owner's machine, real data; CI build a1f6a44d)
Boot ✅ → press start ✅ → START (`SW_TITLECUR = 0`) ✅ → `MAIN00.SCX` ✅ → `SG00_01.SCX` ✅.
The background renders, Vorbis streams open, and there is no crash or hang. Relevant log lines
(the only real-data input you get; never ask for game files, scripts or text):

```
WARN  [Render] Unknown background fade/render mode 720 (supported 0..39); using regular sprite fallback instead of invalid dispatch
WARN  [IO] SaveMemory: SW_MAINTHDP does not name a script thread; saving variables only   (once at scene start, then once per text advance)
ERROR [Audio] Could not open audio file with ID 0 from mountpoint sysse!   (right after "TitleMenu: press start")
DEBUG [Render] SGHD BG bank sample: old W2407(id)=0 W2408(pri)=0 W2411(mode)=0 W1800(surface)=0; shared W4507(id)=503 W4508(pri)=0 W4511(mode)=0 W4513(alpha)=...
INFO  [VM] TitleMenu: press start (SW_TITLECUR = 0)        (title accepted input ~9-10 s after window creation, after the opening movie failed to open)
```

Two builders work in parallel on separate files. Stay inside your own task's files. Asset-free:
no game data, dumps or screenshots in commits. Keep `python -m unittest discover -s tests/compat`
green. Commit on your branch. Don't push.

## Task A (cxa): background-safe smoke tool. Owns `tools/sghd_windows_smoke.ps1`, `docs/windows-smoke.md` (new)
Rework the tool so it runs from a background or automation process:
- **Input:** `PostMessage` `WM_KEYDOWN`/`WM_KEYUP` for `VK_RETURN` (scan code 0x1C) to the Impacto
  main window only. It needs no foreground focus and can never type into another app. Keep the
  old SendKeys path behind `-UseFocusInput`.
- **Capture:** call `SetProcessDPIAware()` first, then `PrintWindow(hwnd, hdc, 2)` sized from the
  DPI-aware window rect. The old screen copy cropped the window on a 150% display, and it captured
  other apps' windows when the game was behind them.
- **Timing:** instead of a fixed sleep, wait (with a timeout) for the log line
  `STUB instruction TitleMenu(type: 1)` or `TitleMenu` readiness, then send press-start. After
  `TitleMenu: press start`, send START.
- New `-AdvanceSteps N -AdvanceIntervalSeconds S`: after START, send Enter N times and
  screenshot each step.
- Report JSON: keep the existing fields and add `title_ready_seconds`.
- `docs/windows-smoke.md`: usage, privacy (outputs stay local), and the junction example
  `gamedata\sghd -> <Steam>\STEINS;GATE\USRDIR`.
- Add `tests/compat/test_windows_smoke_tool.py`. It parses the script text and asserts the
  PostMessage path, DPI awareness, PrintWindow, and that no game paths are hard-coded.

## Task B (cxb): engine findings. Owns `src/` files for these three issues, plus new `tests/compat/test_sghd_round6_*.py`
1. **Background mode 720:** find where the SGHD background fade/render mode is read (the
   W4511/W2411 bank and the render dispatch that logs "Unknown background fade/render mode").
   Work out whether 720 is a packed or scaled form of a supported mode (0..39), for example
   mode*N, or flags in high bits. Base the mapping on how the original scripts or engine encode
   it, as far as the repo's evidence and docs show. If it can't be determined, leave the safe
   fallback and document why. Don't guess-map.
2. **`SaveMemory: SW_MAINTHDP does not name a script thread`:** find what value SGHD stores in
   SW_MAINTHDP and why the lookup fails. Fix it so the main-thread state is saved, or document why
   variables-only is correct.
3. **`sysse` audio ID 0 missing:** check how the `sysse` mount is set up in the sghd profile and
   which archive/ID it should map to (`se.mpk` vs a system SE archive). Fix the mapping, or make
   ID 0 a documented no-op if the original also has none.
Add synthetic tests for each change. Don't touch title/menu code or the smoke tool. Finish with a
summary per issue: changed or explained, and how it was verified.
