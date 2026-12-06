# Windows background-safe smoke tool

`tools\sghd_windows_smoke.ps1` runs a local SGHD title-to-gameplay smoke test.
It starts `impacto.exe` from `-EngineDir`, waits for title-menu readiness,
sends START to that window, and optionally advances through dialogue.

```powershell
powershell -ExecutionPolicy Bypass -File tools\sghd_windows_smoke.ps1 `
  -EngineDir C:\impacto-testing\t6 -Screenshots `
  -AdvanceSteps 3 -AdvanceIntervalSeconds 1 -CloseAfter
```

For a longer unattended run, `-AdvanceSteps` accepts up to 2000. By default
`-Screenshots` captures the setup and final gameplay state, but not every
advance. Set `-ScreenshotEvery N` to capture every Nth advance. The tool stops
advancing when no new `Loading script`, `DialogueText page`, or VM log line has
appeared for `-HangSeconds` (45 seconds by default):

```powershell
powershell -ExecutionPolicy Bypass -File tools\sghd_windows_smoke.ps1 `
  -EngineDir C:\impacto-testing\t6 -AdvanceSteps 2000 `
  -AdvanceIntervalSeconds 1 -ScreenshotEvery 25 -HangSeconds 45 -CloseAfter
```

The report includes the ordered unique `scripts_loaded` list, `last_script`,
the positive-glyph `messages_shown` count, `new_stub_counts`, `error_counts`,
`hang_detected`, `hang_after_seconds`, and `advance_steps_done`. Error classes
are names truncated before their first digit; no dialogue text is included.
Long audio silence output keeps the first 20 intervals and reports the total
in `audio_silences_over_2s_count`.

Input is background-safe by default: Enter is delivered with `PostMessage` to
the Impacto window handle, so it does not require foreground focus and cannot
type into another application. `-UseFocusInput` enables the legacy foreground
`SendKeys` path for troubleshooting only.

Screenshots use DPI-aware `PrintWindow`, not a screen crop. The JSON report is
printed to the console and includes `title_ready_seconds`; local logs and PNGs
are written below a timestamped `smoke-local-*` directory under `-EngineDir`.

## Audio: silent by default, still checked

`-Audio Capture` is the default. The game's audio library (OpenAL Soft) gets a
per-run config through `ALSOFT_CONF`, set only for the `impacto.exe` process the
tool starts. The config selects its wave writer, so decoding, streaming and
mixing all run as usual, but the mixed output goes to `audio.wav` in the run
folder instead of the speakers. Nothing system-wide changes: there is no virtual
device, the default output device is untouched, and no driver is installed. The
JSON report then includes:

- `audio_wav_seconds` and `run_seconds`. A mismatch suggests a wrong rate or pitch.
- `audio_sample_rate`, `audio_channels` and `audio_format`.
- `audio_peak`, `audio_rms` and `audio_channel_rms` (balance between channels).
- `audio_clipped_samples`.
- `audio_silences_over_2s`. Line these up with the log's BGM, voice and SE events.
- `audio_device_errors`.

`-Audio Mute` uses the "No Output" backend: no sound and no file. `-Audio Speakers`
plays through the default device as before; use it for deliberate listening
tests. A capture can't reveal problems with the real output device or driver,
or with switching devices.

Privacy: outputs stay local. The tool does not upload files, contact a service,
or add game data, logs, screenshots, or reports to the repository. Supply only
your own executable and archives. A convenient asset junction is:

```powershell
New-Item -ItemType Junction -Path gamedata\sghd `
  -Target "<Steam>\STEINS;GATE\USRDIR"
```

Replace `<Steam>` with the local Steam library path and create the junction
from the engine directory. The tool only checks for
`gamedata\sghd\script.mpk` before starting.
