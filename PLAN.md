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
Add synthetic tests for each change. Don't touch title/menu code or the smoke tool.

## Task C (cxa, after A): dialogue text is invisible on real data. Owns text/dialogue rendering in `src/text/**`, `src/renderer/**` text paths, `profiles/sghd/{dialogue,font,charset}.lua`, plus new `tests/compat/test_sghd_dialogue_text*.py`
Evidence from the real run (DPI-correct screenshots, owner's machine):
- In `SG00_01.SCX` the main thread advances one message per Enter (0x599 → 0x5b1 → 0x5e1). It
  waits on opcode `01:0d` between messages. The rotating wait icon is drawn at the right of the
  box, and the plain ADV box is drawn at the bottom (Y≈756 of 1080).
- **No glyphs are visible** in the box. The log shows no font, charset or texture error.
  `profiles/sghd/font.lua` is a SingleSheet `Font` sheet with a 64×46 grid. `dialogue.lua` has
  `DefaultFontSize = 48`, `SetFontSizeRatio = 1000.0`, and `ColorTable[0] = {0xFFFFFF, 0x000000}`.
  Text styles are 720p, scaled to the 1080p design.

Find why. Suspects: text position or bounds off the visible box (720p→1080p scaling applied twice
or not at all); a zero glyph size or opacity (`SetFontSizeRatio` or text fade never reaching 1);
the `Font` sprite sheet not bound or the wrong sheet id; the colour index resolving to transparent;
the message page empty because the SGHD text encoding is not decoded into glyphs. Add Debug
logging that makes the cause visible on the next real-data run, e.g. once per page: glyph count,
first glyph dest rect, colour/opacity, font sheet texture id, page/box bounds. Fix what the
evidence in the code shows, test with synthetic data, and leave the Debug log in. No game data. Finish with a
summary per issue: changed or explained, and how it was verified.

## Task D (cxb): record round 6 in the docs. Owns `docs/**` only
Facts only. No logs, screenshots, game text or machine details.
- `docs/threads/07c-title-menu.md`: add a "Round 6 (real Steam data)" section with the PLAN "What
  round 6 showed" results, plus: the first story scene `SG00_01.SCX` loads; its background renders;
  lines advance once per Enter; the dialogue box and wait icon are drawn; **dialogue text is not
  visible** (open, Task C added a Debug snapshot `DialogueText page …`); about 60 s with no crash;
  the title has no artwork; the opening movies are skipped (Bink 2).
- Outcomes of Task B: `sysse` is aliased to `se.mpk`; mode 720 keeps the documented fallback;
  saves stay variables-only because SW_MAINTHDP reads 0 while the story runs on thread 26 (warning
  now logged once).
- Smoke tool (Task A): background-safe input with a 120 ms key hold and Enter retry, DPI-aware
  capture, `-AdvanceSteps`. Link `docs/windows-smoke.md`.
- Update the `docs/project-state.md` "Real Steam boot" row, `docs/compatibility-matrix.md`,
  `docs/roadmap.md` / `docs/thread-index.md` (new row 07d, branch `thread-07d-real-data`, Partial:
  text invisible) and `docs/handoff.md`. The owner's next action is round 7: run
  `tools/sghd_windows_smoke.ps1 -AdvanceSteps 3 -Screenshots` on the new CI build and report the
  `DialogueText page` log lines.

## Task E (cxa): dialogue lines don't wrap on real data. Owns `src/text/**` line layout, `profiles/sghd/dialogue.lua`, and new `tests/compat/test_sghd_text_wrap*.py`
Round 7 fixed invisible text (SGHD `SW_MESWIN0TYPE` now 3172; see `profiles/sghd/scriptvars.lua`).
Text now draws, but long messages stay on one line and run past the right edge of the box. The
real-data snapshot numbers (`DialogueText page` Debug line) show:
- Message of 35 glyphs: `first=(222,768,18,48)` `bounds=(222,768,1426.1,273.0)`
- Message of 67 glyphs: `first=(222,768,33,48)` `bounds=(222,768,1764.0,48.0)`. A single line
  1764 px wide, while `modeWindow=(222,759)` `maxWidth=1527`.
- Message of 30 glyphs: `bounds=(222,768,810,48)`
- Glyph height is 48; the font is a SingleSheet 64x46 grid; `dialogue.lua` has `DefaultFontSize = 48`.

Find why no line break happens when the next word would pass `MaxLineWidth`, and why the
35-glyph message's bounds are 273 high. Look for:
- word-boundary detection for SGHD's charset/encoding (space glyph id and which ids count as
  breakable)
- `MaxLineWidth` units (720p vs 1080p scaling, i.e. 1527 vs 1527 × 1.5)
- line-break or linefeed opcodes in the SGHD text parser

Fix it, and test with synthetic glyph sequences. Keep the Debug snapshot, and add the line count
to it. No game data or text.

## Task F (cxb): record round 7 in the docs. Owns `docs/**` only
Facts and numbers only: no game text, screenshots, logs or machine details.
- `docs/threads/07c-title-menu.md`: add a "Round 7 (real Steam data)" section.
  - **Root cause of the invisible text:** SGHD inherited the common `SW_MESWIN0TYPE = 4422`. In
    the Steam scripts W4420..W4427 is a colour/alpha/priority block (W4420 = 0 or 0xFFFFFF,
    W4421 = 0..256, W4422 = 100/34/14, W4427 = W4422 + 20). The engine read 34 (0x22) as window
    flags, and bit 5 (DontDrawText) hid all text.
  - **Fix:** `profiles/sghd/scriptvars.lua` sets `SW_MESWIN0TYPE = 3172`, paired with
    `SW_MESMODE0 = 3173`; no Steam script references W31xx.
  - **Verified on real data:** text draws, `winType=0x0000`.
  - **Open:** lines don't wrap (a 67-glyph message is 1764 px against `maxWidth` 1527); that's
    Task E.
  - **Smoke tool:** captures were empty transparent PNGs until the HDC was released before saving.
- **Inherited-variable audit** (`docs/compatibility-matrix.md` or `docs/project-state.md`): Steam
  script usage of every engine-read common variable SGHD inherits was checked. Only 4422
  conflicted. One oddity: `W5120 = W5110 + 20` (the priority pattern), while the engine names
  W5110 `SW_MDL1ROTOY`. It's 3D-model only, so it's not changed.
- `docs/handoff.md`: real-data rounds no longer need the owner to download anything. Claude
  fetches CI artifacts headlessly with a read-only token held in a user environment variable.
  Don't name the variable's value or anything secret.
- `docs/thread-index.md` / `docs/roadmap.md`: row 07d becomes Partial: text visible, wrap open.

### Task E follow-up (cxa): review findings and new evidence
Codex review of `06ec74f3`. Fix all three:
1. The forced-break fallback (`textparser.cpp` ~221) can split a ruby base across lines. Never
   break inside a ruby chunk's base; fall back to the chunk's first base character.
2. The reflow loop (~238) recomputes advances with the *current* `FontSize`, which is wrong after
   `STT_SetFontSize`. Shift the moved segment by one constant offset instead (new x = old x -
   (x of first moved glyph - `WindowPos.x`)), so per-glyph sizes and spacing are kept, and set
   `CurrentX` the same way.
3. The break condition changed from the visual `glyph.DestRect.Right()` to the pen position
   `CurrentX`. That changes wrapping for offset/variable-width fonts in other games. Restore the
   original condition unless the evidence below shows it was the cause.

New real-data evidence (numbers only):
- **Space glyph.** In SG00_01 the most frequent glyph id is **63** (4274 times), i.e. the space.
  In `profiles/sghd/charset.lua` id 63 is U+3000, with flags Space | WordStartingPunct.
  Lowercase letters are ids 164+ (e=168, t=183, o=178), flagged Alphabet.
- **Breaks are allowed.** So breaking *at* a space is permitted by the flag rules
  (`cur`: not WordEndingPunct/Alphabet; `prev`: not WordStartingPunct).
- **The check never fired.** The original code would have broken at a space as soon as the width
  check fired, yet a 67-glyph message stayed one line 1764 px wide against the *page's*
  `GetTextModeInfo().MaxLineWidth` = 1527. So the parser's own `ModeInfo` (`textparser.h:47`,
  default `TextModesInfo[0]`) probably has a different `MaxLineWidth` or `WindowPos` than the
  page's mode: wrong mode index, 720p-vs-1080p units, or an unset limit.
- **Add Debug logging** (once per message, numbers only): the parser's `ModeInfo.MaxLineWidth`,
  `WindowPos`, which mode index it used, the max `CurrentX` reached, and whether a break was
  searched for / found. Fix the mismatch if the code shows it.

### Task E2 (cxa): why no break point is found (round 8 evidence)
Round 8 (CI build `63bd628d`, real data) shows the forced fallback working:
- the 67-glyph message is now 2 lines, `bounds` width 1510.5 ≤ `maxWidth` 1527, `maxCurrentX` 1542
- but **`breakSearched=true breakFound=false`**, so it's split mid-word

Static evidence says a break should be found:
- Spaces in SG00_01 are glyph token 0x803F (id 63). There's no SetLeftMargin token in the text.
- Replicating `profiles/common/charset.lua` + `profiles/sghd/charset.lua` gives these flags:
  - id 63: Space|WordStartingPunct
  - ids 164–183 (lowercase letters): Alphabet
  - id 193: WordEndingPunct|Alphabet
- With those flags, the loop in `TextParser::ParseStringToken<STT_Character>` breaks at the space.

So at runtime either the glyph `CharId`s or `StringToken::GetFlags` differ. Add a Debug log, numbers only:
- **When a break search fails:** `LastLineStart`, `Glyphs.size()`, and for the last 12 glyphs
  `CharId` and `GetFlags(CharId)`.
- **Once at charset load** (`Profile::Charset::Load`): the number of flag entries, and the flags
  of ids 0, 63, 164 and 193.

Then fix the root cause if the code makes it clear: for example a different key or offset
between charset ids and token values (0x8000 bit, or ids shifted by the font), or the flags never
being loaded for SGHD. Tests stay synthetic.

## Task H (cxb): record rounds 8 to 10 in the docs. Owns `docs/**` only
Facts and numbers only; no game text, screenshots or logs.
- `docs/threads/07c-title-menu.md`: add "Rounds 8–10 (real Steam data, fetched headlessly)".
  - **Round 8 (`63bd628d`):** the 67-glyph message wraps to 2 lines inside `maxWidth` 1527, but
    `breakFound=false` (forced mid-word split).
  - **Round 9 (`a78a21c1`):** the space glyph 63 loads with flags 3 (Space|WordStartingPunct from
    our generated SGHD charset), and at runtime has flags 5/7. The game's own `SetNGmoji`
    instruction adds WordEndingPunct ("may not start a line") to the space. Impacto breaks *at*
    the space, so no break point existed in any English line.
  - **Fix (`c63a23e1`, `11d54452`):** a Space glyph is always a valid break point (leading
    spaces are dropped from the new line), unless the next non-space glyph is WordEndingPunct (no
    closing quote at line start). `tools/gen_sghd_charset.py` no longer flags spaces as
    WordStartingPunct, a deliberate divergence from the PS3 list.
  - **Round 10 (`11d54452`):** `breakFound=true`; the line wraps at a word boundary, width 1434
    ≤ 1527.
- **Smoke tool:** `-Audio Capture` is the default (silent runs through OpenAL Soft's wave writer,
  per process); see `docs/windows-smoke.md`. Real-data runs reported peak ~0.52, 0 clipped
  samples, and capture length matching run length.
- `docs/project-state.md`, `docs/compatibility-matrix.md`, `docs/thread-index.md` and
  `docs/roadmap.md`: dialogue text renders and wraps on real data, so mark row 07d accordingly.
  Remaining known items: title artwork missing, background mode 720 fallback, phone stubs, movies
  (Bink 2) skipped.
- `docs/handoff.md`: real-data rounds need no owner action. Claude fetches CI builds headlessly,
  and test runs are silent.

# Thread 07e: play further, headlessly
Same rules: asset-free, stay inside your own files, commit on your own branch, keep tests green.

## Task I (cxa): long-run smoke mode. Owns `tools/sghd_windows_smoke.ps1`, `docs/windows-smoke.md`, `tests/compat/test_windows_smoke_tool.py`
- **Long runs:** `-AdvanceSteps` up to 2000. New `-ScreenshotEvery N` (default 0 = only at the
  end); keep today's behaviour when `-Screenshots` is used without it.
- **Hang detection:** stop advancing and report a hang when the log has had no new
  `Loading script`, `DialogueText page` or VM line for `-HangSeconds` (default 45).
- **Report additions** (numbers and names only, never text):
  - `scripts_loaded`: the ordered, de-duplicated list of `Loading script "X"` names
  - `last_script`
  - `messages_shown`: the count of `DialogueText page 0: glyphs=[1-9]`
  - `new_stub_counts`: STUB instruction name → count
  - `error_counts`: ERROR line class → count, using the message text up to the first digit
  - `hang_detected` and `hang_after_seconds`
  - `advance_steps_done`
- Keep the `-Audio` behaviour. Silences can now be long and many: keep only the first 20 plus a
  total count.
- Tests: assert the new parameters and fields, and that no screenshot is taken per step by default.

## Task J (cxb): missing title artwork. Owns `src/hud/**/titlemenu*`, `src/games/sghd/**` title code, `profiles/sghd/hud/titlemenu.lua`, `profiles/sghd/sprites.lua`, new `tests/compat/test_sghd_title_art*.py`
- **Evidence (real data, round 6+):**
  - The title flow works: press start, then START with `SW_TITLECUR = 0`.
  - **No title artwork or logo is drawn.** The screen shows only the default/plain background
    and the menu.
  - `_STARTUP_WIN.SCX` drives the title through the common variables SW_TITLEDISPCT W2119,
    SW_TITLEMODE W2115 and SW_TITLECUR W2139.
  - At startup it runs `10 01 LoadBackground (W 2307) (W 2306)` (album bank), and title
    instructions `TitleMenu(type: 0/1)` are stubs.
- **Find** what the SGHD title menu needs in order to draw: which sheet, sprites and background
  (title BG id, `system.mpk` or `bg.mpk` entries), and whether `TitleMenuType.SGHD` renders
  anything or expects the script to draw through backgrounds.
- **Fix** what the code and profile evidence show. Add a Debug log once per title show, numbers
  only: title sheet id, sprite count drawn, background id/surface, alpha. That way the next
  real-data run confirms it.
- Tests stay synthetic. No game data.

## Task K (cxa): stall diagnostics. Owns `src/vm/**` heartbeat code, `src/text/dialoguepage.*` debug, `src/audio/**` debug, new `tests/compat/test_sghd_stall_heartbeat.py`
Real data, long run: after ~72 messages a new scene loaded, a voice Vorbis stream was created, and
the next 63-glyph message began typing. Its reveal froze after ~4 glyphs; Enter had no effect for
6+ minutes. The process stayed alive and BGM continued. Nothing is logged while stuck.
- Add a Debug heartbeat, every 5 s of game time **only while there has been no new message
  page**. It is numbers only, one line:
  - for each active VM thread: script buffer id, IP, current opcode bytes, wait counter /
    `WaitSec`-style state, thread group, and flags
  - dialogue page 0: AnimState, typewriter progress (glyphs shown / total), auto/skip flags,
    `TextIsFullyOpaque`, and the fields the typewriter uses for voice sync (voice channel
    playing?, position/duration, `IsSyncedWithAudio`/`ParallelStartGlyphs` or similar)
  - the voice audio channel: state, position, duration and the stream's decode error flag
- Read `src/text/typewritereffect.*` and the SGHD voice/`MesSetID` handling. If a cause is
  evident from the code (e.g. a reveal synced to a voice whose duration is 0 or unknown, so
  progress never advances), fix it with a safe fallback: never let a voice stall a reveal. Keep
  the heartbeat either way.
- Synthetic tests only.

## Task L (cxa): advance stall at MesMain. Owns `src/vm/inst_dialogue.cpp`, `src/text/dialoguepage.*`, `src/vm/vm.cpp` heartbeat, new `tests/compat/test_sghd_mesmain_advance.py`
Real data, round 11 (build `e0a1fc1a`). The numbers, from the heartbeat (identical for 110 s+):
- **State:**
  - 23 messages advanced normally.
  - Then a 35-glyph message is fully shown: typewriterProgress 1.000, fullyOpaque 1, the wait
    icon visible on screen.
  - Enter (WM_KEYDOWN/UP, which worked for the previous 23) no longer advances.
- **Log just before the stall:**
  - `Creating Vorbis stream`
  - TextParser/`DialogueText page 0: glyphs=63 lines=2` (the *next* message was parsed)
  - The heartbeat still reports page0 glyphsTotal=35 shown=35.
  - voiced=1, voicePlaying=0, voiceState=0 (stopped), voicePosition 0, voiceDuration 0,
    voiceSynced=1, auto=0, skip=0, animState=0.
- **Threads:**
  - Thread 26 (buf 3, group 5) is at `InstMesMain` (01:0D), wait=0.
  - The main thread 24 (buf 0, group 1) is at `InstWait` (00:05).
- **Same place in round 10 (old build):** the following 63-glyph voiced message began typing
  and froze after ~4 glyphs.
- **Questions to answer from the code:**
  1. Why does a second AddString (63 glyphs) happen while the page still holds the 35-glyph
     message?
  2. What page state is MesMain looping on (add `pageState` and `AdvanceMethod` to the
     heartbeat)?
  3. Is the voice for the new message created but never played, e.g. a `MesSetID`/voice
     channel start that never fires, and does something wait on it?
- Fix what the code shows; keep numbers-only diagnostics.
- **Never let a non-playing voice block the advance or the reveal.**
- Synthetic tests only.

## Task M (cxb): title artwork not visible on real data. Owns the same files as Task J
Round 11 log: `TitleArt sheet=30 sprites=1 background=30 surface=4 alpha=0.031 mainMenu=false`
(logged once, at the first frame of the fade). The press-start and title-menu screenshots show
the game's first-scene backdrop with no title art; only a faint grey box sits near the top
right.
- Check the following:
  - Does `SW_TITLEDISPCT` ever reach 32 (log alpha each time it changes, not only once)?
  - Is the title drawn *under* the script's background layers (render order / layer)?
  - Is the title drawn before the background loads and then covered?
- Fix it so the title art is visible at full alpha when the menu is interactive.

## Task N (cxb): title art drawn but not visible. Owns the same files as Task J, plus the SGHD render-order code it touches
Round 12 (build `8f2be030`): the fade now works.
- **Log:** `TitleArt` alpha steps 0.031 → 0.281 → 0.531 → 0.781 → 1.000 (press start), then
  `sprites=6 alpha=1.000 mainMenu=true`, with sheet 30 and surface 4.
- **Screenshots** (press start and title menu): the full screen still shows the script's
  first-scene background. The only title element is a small box (~100×100 px at 1080p) near the
  top-right corner, around x 1740–1840, y 70–180.
- **Find the cause.** Candidates:
  - (a) Render order: script background layers are drawn after/over the title menu. Check
    where `UI::TitleMenuPtr->Render()` sits relative to `Background2D` layers in the SGHD
    render path / `Renderer` layer loop.
  - (b) The sheet `Title` (system.mpk entry 30) is loaded at the wrong size, so the 1920×1080
    crop samples only a corner; or its sheet `DesignWidth`/`DesignHeight` in
    `profiles/sghd/sprites.lua` is wrong.
  - (c) Surface 4 is a different texture than TITLE_CHIP.DDS.
- **Log once:** the sheet design size, the texture's real pixel size, and the frame's draw order
  index of the title vs the backgrounds (numbers only).
- Fix it so the full 1920×1080 title art covers the screen at press start and in the menu.

## Task N2 (cxb): redo Task N per review. Do not merge `6faa80e6` as-is; build on it in agent-b
Review of `6faa80e6`:
- **Remove `GetSpriteSheetDimensions`.** It calls `glBindTexture` mid-frame without a flush or
  restore, which corrupts the batch. `glGetTexLevelParameteriv` is also missing on GLES 3.0
  (iOS).
- **Remove the dark backing quad.** It masks the bug.
- **Remove the static `drawOrder` counter.** It is meaningless; the title is already the final
  overlay (`src/game.cpp` ~763).

The likely real cause is the art itself:
- The Title sheet is 3072×1536 and the crop is (0,0,1920,1080), drawn full-screen and last at
  alpha 1.
- Yet only a ~100 px element near the top right is visible.
- So either the texture bound for the Title sheet is not TITLE_CHIP.DDS decoded correctly, or
  that region is transparent in what was uploaded.

Instead:
1. Where the sheet's texture is loaded (system.mpk entry 30: the DDS path, BC/DXT decode,
   `Texture::Load` / `SubmitTexture`), log once and numbers only:
   - archive and entry id
   - load success
   - the DDS FourCC/format
   - decoded width × height
   - the returned texture id
   - the **alpha coverage** of the decoded pixels inside (0,0,1920,1080): the % of pixels with
     alpha > 0, and the mean alpha

   Cache width/height at load instead of querying GL.
2. Check that `Sheet.Texture` for "Title" is the id returned by that load. Is it reloaded or
   aliased by a later LoadSurf (surface 4)?
3. Fix whatever the code shows: decode, sheet binding, or crop. Keep tests synthetic.

## Task P (cxa): engine main-loop freeze after a voice stream opens. Owns `src/audio/**`, `DialoguePage::PlayLine` in `src/text/dialoguepage.cpp`, a new `src/watchdog.*`, its hook in `src/game.cpp`, `CMakeLists.txt` source list, and new `tests/compat/test_engine_watchdog.py`
Corrected real-data evidence (rounds 10 and 11; the round-11 heartbeat numbers came from an
earlier quiet period and are not evidence):
- **The freeze:** the whole game loop freezes. The log goes silent for 100 s+ with no
  heartbeat, the window stops answering messages, and OpenAL keeps mixing BGM.
- **The trigger:** it happens right after `Creating Vorbis stream` for the voice of a newly
  parsed message (`DialogueText page 0: glyphs=63`).
- **It's intermittent:** round 12 passed the same point.

The work:
1. **Watchdog thread.**
   - A global atomic "phase" id plus a main-loop tick counter.
   - A watchdog thread: if the tick counter does not move for 10 s, log ONE line
     `Watchdog: main loop stalled seconds= phase= phaseEnteredAgo=`, then again only if the
     phase changes. Numbers and phase names only; no text.
   - Mark phases (cheap enum stores) around:
     - VM update
     - `DialoguePage::PlayLine`: voice `Io::VfsOpen`, `AudioStream::Create` (the Vorbis
       `ov_open_callbacks`), `AudioChannel::Play` and its initial buffer fill/queue
     - `Audio::AudioUpdate` / each channel's update
     - render / `Window->Swap`
   - The watchdog must be joinable and stop on shutdown.
2. **Read the code paths above** for anything that can block or spin forever on the main
   thread:
   - a read loop that gets 0 bytes without EOF
   - an `ov_read` loop for a stream with Duration 0
   - a seek callback that never advances
   - OpenAL buffer queue/unqueue waits (`alGetSourcei` processed-buffers loops)
   - a mutex shared with the OpenAL/streaming thread
   
   Fix whatever the code clearly shows, with a bounded loop or a fail-open path, and keep the
   watchdog regardless.
3. Synthetic tests only: the static presence of the watchdog and its phases, and any bounded
   loop you add.

## Task N3 (cxb): the title texture is overwritten by a screen capture. Owns `src/renderer/opengl/renderer.cpp` `CaptureScreencap`, `src/effects/{blur,mosaic}.cpp/.h`, the title-sheet diagnostics in `src/profile/sprites.cpp`, and new `tests/compat/test_screencap_texture_ownership.py`
Round 13 (build `4ca0c190`):
- `SGHD TitleTexture archive=system entry=30 success=true fourcc=DXT5 decoded=(3072,1536)
  texture=4 alphaCoverage=100.000 meanAlpha=255`. The atlas is fine and fully opaque in
  (0,0,1920,1080).
- The title screenshot is nearly identical to a gameplay screenshot of the same story scene:
  mean abs RGB diff 6.5 per pixel over the top area. So the "title" texture (GL name 4) shows
  the story frame.

Leads to verify, and fix what is confirmed:
1. **`Renderer::CaptureScreencap` (opengl/renderer.cpp ~1190–1230)** sets
   `sprite.Sheet.DesignWidth/Height = viewport` BEFORE comparing them to the viewport. The
   regenerate branch is dead, so it always `glCopyTexImage2D`s into whatever
   `sprite.Sheet.Texture` holds.
2. **Stale GL texture names in effects:**
   - `Mosaic` (mosaic.cpp ~17) and `Blur` (blur.cpp ~22–33) `FreeTexture` their capture
     texture in the destructor or on re-init, but a copy or the old member can keep the
     freed name.
   - If GL later reuses that name for the Title sheet (4), the next capture copies the screen
     into the title texture.
   - Check for copies of these objects (copy constructors, temporaries, vector reallocation),
     and whether the effect is init'd before `LoadSpritesheets`.
3. **Add a Debug log in `CaptureScreencap`** (numbers only, once per distinct texture id):
   texture id, viewport size, and whether that id equals any `Profile::SpriteSheets` texture
   (log the sheet name, e.g. "Title"). That proves the alias on the next real run.
4. **Fix:**
   - Effects own their texture safely: zero the member after `FreeTexture`; delete copy, or
     make it move-only.
   - Make `CaptureScreencap` refuse to write into a texture that belongs to a loaded sprite
     sheet: create a new one instead.
   - Fix the dead regenerate check by comparing the old dims first.
   - Mind other games (CHLCC/CCLCC call `CaptureScreencap` too); keep their behaviour.

## Task Q (cxb): SGHD background not drawn when a scene returns to an earlier background

Facts from round 17 (build d7914f8c, Windows, real data, numbers only):
- Shared BG bank sampler (`SGHD BG bank sample`, Render channel) shows W4507(id) sequence:
  59 -> 36 (msg 28) -> 35 (msg 47) -> 52 (msg 96) -> 36 again (msg 130). mode=0, alpha=256,
  F2400(show)=true, W3400(surface)=1 throughout.
- Screenshots: step 100 and step 200 (ids 35/52) render the background correctly. Step 300 and
  the final capture (id 36, second time) are black above the text box: mean brightness 5.9
  versus 114.6 for bg.mpk entry 36 itself (decoded locally; it is a normal 1920x1080 RGBA PNG).
- No error, no "Unknown background" event near msg 130. Only one mode-720 fallback, at the
  title. The text box and name plate still draw.

Find why the background is not drawn after id 36 is shown a second time, and fix it:
1. Trace the SGHD background load and draw path for the shared bank (W4507/W3400): how a
   load request picks the target surface/buffer, any "already loaded" or same-id short-circuit,
   async load completion, and which buffer the renderer draws.
   - Suspects: a cache keyed by id that skips reloading while the buffer was reused or freed
     by 35/52; surface 1 loaded while buffer 0 is drawn; a loaded flag never set on a re-load.
2. Add a Debug log, numbers only, logged on change: bg load request (bank, id, target
   buffer), load completion (buffer, texture id, size, success), and the buffer and texture id
   the renderer draws for the shared bank.
3. Fix the confirmed cause. Keep the behaviour of other games.
4. Add an asset-free test under tests/compat in the style of the existing ones.
Do not put game text, images or file contents in code, tests, commits or logs.

## Builder conventions (from round 18 on)
The builder does its own real-data runs, log analysis and CI watching, and reports numbers only
in its final message.
- Smoke runs: `tools/sghd_windows_smoke.ps1 -EngineDir C:\impacto-testing\<dir> -Screenshots
  -CloseAfter` with the default -Audio Capture (silent). Builds come from
  `scratchpad\fetch_artifact.ps1 -Sha <sha> -Dest C:\impacto-testing\<dir>` after CI passes on
  the pushed branch.
- CI: poll `https://api.github.com/repos/Tasnemo/impacto-ios/actions/runs?head_sha=<sha>` every
  60 s with `Authorization: Bearer <token>`, where the token is read in PowerShell with `[Environment]::GetEnvironmentVariable('IMPACTO_GH_TOKEN','User')`. It is a Windows user variable, so `$env:` is empty in builder shells (Task R got HTTP 401). The same applies to fetch_artifact.ps1: run it from PowerShell. Never print the
  token.
- Before blaming the engine for a hang, check System log Kernel-Power events 88/42 (thermal
  sleep). The report fields system_sleep_events and thermal_events give these.
- No game text, images or file contents in code, tests, commits, logs or the report.
- Commit only when `python -m unittest discover -s tests/compat` passes.

## Task R (cxa): black frame late in SG00_01
Round 18 (build 85960ad7): screenshot upper-area brightness at steps 50/100/150/200/250/300 was
114/162/162/162/126/5.9. The final frame was 5.9 too. 142 messages, no hang, 0 thermal events.
- Task Q's logs show bg id 36 loaded on surfaces 0 and 1 (1920x1080) and drawn with real
  textures, so the black is not the reload bug.
- A 1x1 black colour background (id 0xFF000000) is also used.
1. Add Debug logs, numbers only and logged on change, for the full-screen state that could
   produce black: background colour/1x1 loads per bank, screen fade/mask (and their alpha),
   full-screen effects, SW_* display flags for each bank, and bank priority/order.
2. Push agent-a, wait for CI, fetch the build, and run 300–330 steps with -ScreenshotEvery 25.
   Find the message index where the frame turns black and the state change at that moment.
3. Decide whether it is scripted (a black fill or fade the original also shows) or a bug. If
   it is a bug, fix it with an asset-free test, then rerun to confirm.
4. Report: brightness per screenshot, the state numbers at the transition, and the verdict.
Files owned: src/background2d.*, src/game.cpp render path, src/vm/inst_graphics2d.cpp, the
mask/effects sources, and tests/compat/test_sghd_black_frame*.py.

## Task S (cxb): unrecognized text token 0x14
Round 17/18 log: "Encountered unrecognized token 0x14 in string", twice, around messages
106–107 of SG00_01.
1. Find what 0x14 means in the SC3 string format. Use impacto's own token tables for other
   games and profiles, the existing parser in src/text/, and public SC3 documentation.
   Don't use game text.
2. Implement it in the text parser, for SGHD (and other games if it's shared), with an
   asset-free test that uses synthetic byte strings.
3. Push agent-b, wait for CI, then do a real-data run (300 steps) and report the count of
   that error (expect 0) and messages_shown.
Files owned: src/text/** and tests/compat/test_sghd_token_0x14.py.

### Task R follow-up (cxa)
c845c9d1 added diagnostics, but no real run happened (CI check got 401; see the token note in
Builder conventions). Wait for CI on agent-a, fetch the build, and run 330 steps with
-ScreenshotEvery 25. Report the brightness per screenshot, the state numbers at the
transition, and the verdict (scripted or bug). If it is a bug, fix it.

### Task S follow-up (cxb)
Review of 2d6ff11d: no known SC3 table gives 0x14 a 2-byte argument (SC3Tools/MagesTools
documents 0x13 as u16 and 0x15 as an expression, and omits 0x14). Treating it as u16 can eat
two glyph bytes.
- Settle this from the real script bytes, locally and numbers only:
  - For each 0x14 occurrence in SG00_01's strings, report the next 4 bytes as categories only:
    glyph (>=0x80 pair start), known token id, or terminator.
  - Report whether the text decodes into valid glyphs with a 0-, 1- or 2-byte argument.
- Implement the argument length the data supports. Make AddFlags and the Sc3Stream reader
  (text.cpp ~116-151) tolerate it too.
- Then do the real-data run (300 steps) after CI: report the error count (expect 0),
  messages_shown, and whether glyph counts of the affected pages change.

## Task T (cxa, after R): play through to the end of SG00_01
- Start from the merged R/S build.
- Run silent real-data runs, chained, with more steps (-AdvanceSteps up to 2000 and
  -ScreenshotEvery 50) until the log shows the next script after SG00_01, or a hang or stall.
- For each stop, report as labelled numbers:
  - messages_shown, last_script, hang/thermal fields, and new stub/error classes with counts
  - the brightness of each screenshot
- Fix engine bugs found on the way, one commit each, each with an asset-free test. Scripted
  waits (choices, the phone trigger, movies) count as findings, not bugs: report the stub name
  and its count.

## Task U (cxb, after S): Encyclopedia and Phone stubs
- Rounds 17/18 log STUB Encyclopedia(type 0) once, and STUB Phone types
  0x4/0x5/0xf/0x11/0x13/0x1e.
1. Read how other impacto games implement Phone/Encyclopedia (CHLCC, CCLCC, RNE) and what
   SGHD's opcodes need. Implement the minimal non-blocking behaviour so the script's
   expectations (return values, flags) are met: the TIPS unlock flag, and phone state work
   that has no UI.
2. Asset-free tests. Then a real-data run of 300 steps: report the stub counts (expect them
   gone or reduced), messages_shown and hang_detected.
3. Separately, a docs update in docs/threads for rounds 11–18. Facts and numbers only: the
   thermal-sleep finding, the frame cap, the title menu, the bg reload fix, and the 0x14 token.

## Track 2: native Metal backend (iOS). Milestone M0 (cxb): build a stub backend
Goal of the track: a `src/renderer/metal/` backend on metal-cpp, modelled on
`src/renderer/vulkan/`. Shaders: Vulkan GLSL -> SPIR-V -> MSL via SPIRV-Cross -> metallib,
built on CI macOS. No Mac is available locally: every check runs on the CI macOS runner and
the iOS Simulator.
M0:
1. Add a CMake option `IMPACTO_RENDERER_METAL` (default OFF), enabled for iOS only. Add a
   `GraphicsApi::Metal` value and a Metal backend that implements every `IRenderer` virtual in
   src/renderer/renderer.h as a logged no-op or minimal stub, plus window creation via
   SDL3's Metal view (`SDL_Metal_CreateView`).
2. Pull in metal-cpp as a pinned dependency (vcpkg port if one exists, else a pinned CMake
   FetchContent with a hash). Follow metal-cpp ownership rules: `NS::TransferPtr` for
   `new*`/`alloc` results, an autorelease pool per frame.
3. CI: an extra iOS ARM64 configuration with `IMPACTO_RENDERER_METAL=ON` must compile and
   link. Keep all existing jobs unchanged and green.
4. Asset-free tests in tests/compat/test_metal_backend.py: the option exists, every renderer
   virtual is overridden in the Metal class, and the CI job exists.
Report: CI conclusion per job, and the count of virtuals implemented vs in renderer.h.
Files owned: src/renderer/metal/**, CMakeLists.txt (Metal option block only),
.github/workflows/desktop-ios.yml, vcpkg.json (if needed), tests/compat/test_metal_*.py.

## Track 2 M1 (cxb): Metal shader pipeline in CI
M0 is merged at e202ef76.
1. At build time (iOS + IMPACTO_RENDERER_METAL=ON only), compile every Vulkan GLSL shader
   (src/shaders/vulkan, 48 files) to SPIR-V with glslang (glslangValidator), then to MSL with
   SPIRV-Cross (`--msl --msl-version 20400 --msl-ios`). Keep the descriptor -> [[buffer]] /
   [[texture]] / [[sampler]] mapping deterministic, and emit a small generated header that
   lists each stage's resource bindings for the M3/M4 backend code.
2. Compile all MSL with `xcrun -sdk iphoneos metal` / `metallib` into one `impacto.metallib`
   bundled in the app. Do the same for the simulator SDK in the simulator job.
3. Pin the glslang and SPIRV-Cross versions (vcpkg or FetchContent with a hash). Nothing
   changes when the option is OFF.
4. At Metal device creation in the stub, load the metallib and log `MetalShaders
   functions=<n>`. The CI simulator job asserts n == the expected stage count.
5. Asset-free tests: tests/compat/test_metal_shaders.py, checking the shader count in the
   source tree equals the count in the CMake list, and that the converter flags are present.
Report labelled: shaders_found, msl_generated, metallib_functions, ci per job.
Files owned: CMakeLists.txt (Metal block), cmake/metal_shaders.cmake (new),
src/renderer/metal/**, .github/workflows/desktop-ios.yml, vcpkg.json, tests/compat/test_metal_*.py.

## Task V (cxa): verify that character sprites display
No check exists yet: the smoke runs only measure background brightness.
1. Add change-only Debug logs, numbers only, gated like the Task R diagnostics
   (`CheckLogConfig(LogLevel::Debug, LogChannel::Render)`):
   - CHAload/CHAswap/CHArelease/CHAcopy: slot, chara id, buffer, success, texture
     id/size on load complete.
   - Per chara slot, on change: shown flag, texture, alpha, priority/layer, bounds.
2. On a real run (2ac130d4 or newer, 0.7 s/step, 600 steps, -ScreenshotEvery 25), report
   labelled lines:
   - chara_loads, chara_load_failures, distinct_chara_ids, frames_with_visible_chara (from the
     change log)
   - for 5 screenshots where a chara is logged visible: brightness of the centre column
     (x 35–65%, y 10–70%) next to the background-only expectation, as screenshot:value
3. If loads happen but nothing is visible (zero bounds, alpha 0, a wrong layer, or a missing
   texture), fix it with an asset-free test.
Files owned: src/character2d.*, src/vm/inst_graphics2d.cpp (CHA instructions), the src/game.cpp
render diagnostics block, and tests/compat/test_sghd_chara*.py.
