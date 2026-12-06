# Windows background-safe smoke tool

`tools\sghd_windows_smoke.ps1` runs a local SGHD title-to-gameplay smoke test.
It starts `impacto.exe` from `-EngineDir`, waits for title-menu readiness,
sends START to that window, and optionally advances through dialogue.

```powershell
powershell -ExecutionPolicy Bypass -File tools\sghd_windows_smoke.ps1 `
  -EngineDir C:\impacto-testing\t6 -Screenshots `
  -AdvanceSteps 3 -AdvanceIntervalSeconds 1 -CloseAfter
```

Input is background-safe by default: Enter is delivered with `PostMessage` to
the Impacto window handle, so it does not require foreground focus and cannot
type into another application. `-UseFocusInput` enables the legacy foreground
`SendKeys` path for troubleshooting only.

Screenshots use DPI-aware `PrintWindow`, not a screen crop. The JSON report is
printed to the console and includes `title_ready_seconds`; local logs and PNGs
are written below a timestamped `smoke-local-*` directory under `-EngineDir`.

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
