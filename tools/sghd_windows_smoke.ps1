<#
.SYNOPSIS
  Run a local STEINS;GATE title-to-gameplay smoke test on Windows.
.DESCRIPTION
  Uses only the owner's own game archives and executable. Logs and optional
  screenshots stay local; nothing is sent to GitHub or added to the repo.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\sghd_windows_smoke.ps1 -EngineDir "C:\impacto-testing\t6" -Screenshots
#>
param(
  [Parameter(Mandatory=$true)][string]$EngineDir,
  [int]$TitleWaitSeconds = 30,
  [int]$GameplayWaitSeconds = 25,
  [switch]$Screenshots,
  [switch]$CloseAfter,
  [switch]$UseFocusInput,
  [ValidateRange(0, 2000)][int]$AdvanceSteps = 0,
  [ValidateRange(0, 3600)][double]$AdvanceIntervalSeconds = 1,
  [ValidateRange(0, 2000)][int]$ScreenshotEvery = 0,
  [ValidateRange(1, 86400)][double]$HangSeconds = 45,
  # Detector self-test only: suspend the game process after this advance step
  # (a real frozen engine loop: no log, window stops answering), then resume
  # it once the hang is reported so it can close normally. 0 = off.
  [ValidateRange(0, 2000)][int]$TestFreezeAfterStep = 0,
  # Capture (default): the full audio path runs, but OpenAL Soft writes the
  # mixed output to audio.wav instead of the speakers; the report gets level,
  # clipping and silence checks. Mute: no output at all. Speakers: as before.
  # Only the impacto process started here is affected; no system setting changes.
  [ValidateSet("Capture", "Mute", "Speakers")][string]$Audio = "Capture"
)
$ErrorActionPreference = "Stop"
$EngineDir = (Resolve-Path -LiteralPath $EngineDir).Path
$exe = Join-Path $EngineDir "impacto.exe"
$assets = Join-Path $EngineDir "gamedata\sghd\script.mpk"
if (!(Test-Path -LiteralPath $exe)) { throw "impacto.exe is missing from EngineDir" }
if (!(Test-Path -LiteralPath $assets)) { throw "Move your own MPKs into gamedata\sghd first" }

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
public static class ImpactoWindow {
  public const uint WM_KEYDOWN = 0x0100;
  public const uint WM_KEYUP = 0x0101;
  public const uint VK_RETURN = 0x0D;
  [StructLayout(LayoutKind.Sequential)]
  public struct Rect { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll", SetLastError = true)] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll", SetLastError = true)] public static extern bool PostMessage(IntPtr hWnd, uint message, UIntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll", SetLastError = true)] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint nFlags);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out Rect rect);
}
'@

# Do this before resolving the game window rectangle or creating a bitmap.
if (![ImpactoWindow]::SetProcessDPIAware()) { throw "Windows refused process DPI awareness" }

function Get-MainWindow([System.Diagnostics.Process]$proc) {
  for ($i = 0; $i -lt 100; $i++) {
    $proc.Refresh()
    if ($proc.HasExited) { throw "Impacto exited before opening a window" }
    if ($proc.MainWindowHandle -ne [IntPtr]::Zero) { return $proc.MainWindowHandle }
    Start-Sleep -Milliseconds 250
  }
  throw "No visible title window within 25 seconds"
}

function Send-SafeEnter([IntPtr]$window) {
  if ($UseFocusInput) {
    [void][ImpactoWindow]::SetForegroundWindow($window)
    Start-Sleep -Milliseconds 200
    if ([ImpactoWindow]::GetForegroundWindow() -ne $window) {
      throw "Windows refused foreground focus: won't type into a different app"
    }
    [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
    return
  }

  # LPARAM: repeat count 1, scan code 0x1c, plus key-up transition bits.
  $scanCode = [IntPtr]::new(0x001C0001)
  $keyUp = [IntPtr]::new([int64]0xC01C0001)
  if (![ImpactoWindow]::PostMessage($window, [ImpactoWindow]::WM_KEYDOWN,
                                    [UIntPtr][ImpactoWindow]::VK_RETURN, $scanCode)) {
    throw "PostMessage(WM_KEYDOWN) failed"
  }
  # Impacto samples key state once per frame: hold the key across a few
  # frames or the press is released before any frame sees it.
  Start-Sleep -Milliseconds 120
  if (![ImpactoWindow]::PostMessage($window, [ImpactoWindow]::WM_KEYUP,
                                    [UIntPtr][ImpactoWindow]::VK_RETURN, $keyUp)) {
    throw "PostMessage(WM_KEYUP) failed"
  }
}

function Read-Log([string]$path) {
  if (Test-Path -LiteralPath $path) { return Get-Content -LiteralPath $path -Raw }
  return ""
}

. (Join-Path $PSScriptRoot "smoke_hang_detector.ps1")
$script:SkippedScreenshots = 0
$script:TestFrozen = $false
if (-not ("SmokeFreeze" -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SmokeFreeze {
  [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr process);
  [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr process);
}
'@
}

function Wait-ForLogMarker([string]$path, [string]$pattern,
                           [System.Diagnostics.Stopwatch]$timer, [int]$timeoutSeconds,
                           [string]$description) {
  $deadline = $timer.Elapsed.TotalSeconds + $timeoutSeconds
  while ($timer.Elapsed.TotalSeconds -lt $deadline) {
    if ((Read-Log $path) -match $pattern) { return $timer.Elapsed.TotalSeconds }
    Start-Sleep -Milliseconds 250
  }
  throw "Timed out waiting for $description"
}

# The title accepts input only after its fade-in, a moment after the
# TitleMenu stub is logged, so a single early Enter is lost. Resend until the
# log confirms the expected reaction (bounded by the timeout).
function Send-EnterUntilLogMarker([IntPtr]$window, [string]$path, [string]$pattern,
                                  [System.Diagnostics.Stopwatch]$timer, [int]$timeoutSeconds,
                                  [string]$description) {
  $deadline = $timer.Elapsed.TotalSeconds + $timeoutSeconds
  while ($timer.Elapsed.TotalSeconds -lt $deadline) {
    if ((Read-Log $path) -match $pattern) { return $timer.Elapsed.TotalSeconds }
    Send-SafeEnter $window
    # 4 s, not 1.5 s: a retry sent while the game is still reacting to the
    # previous press lands on the next screen (round 14: the press-start retry
    # selected START, so the title menu was never on screen for its capture).
    $retryAt = [Math]::Min($deadline, $timer.Elapsed.TotalSeconds + 4)
    while ($timer.Elapsed.TotalSeconds -lt $retryAt) {
      if ((Read-Log $path) -match $pattern) { return $timer.Elapsed.TotalSeconds }
      Start-Sleep -Milliseconds 250
    }
  }
  throw "Timed out waiting for $description"
}

function Get-PowerEventCount([datetime]$since, [int]$id) {
  try {
    return @(Get-WinEvent -ErrorAction Stop -FilterHashtable @{
      LogName = "System"; ProviderName = "Microsoft-Windows-Kernel-Power"
      Id = $id; StartTime = $since }).Count
  } catch [System.Exception] {
    # "No events were found" is a normal, clean run.
    if ($_.Exception.Message -match "No events were found") { return 0 }
    return $null
  }
}

function Capture-Window([IntPtr]$window, [string]$path) {
  # PrintWindow waits for the target to paint: on a frozen game it blocks,
  # which also stalled the hang detector (round 11: hang reported ~65 s late).
  if (!(Test-WindowResponding $window)) {
    Write-Warning "Window not responding; skipped screenshot $(Split-Path -Leaf $path)"
    $script:SkippedScreenshots++
    return
  }
  # The window can still freeze between that check and PrintWindow, so the
  # capture itself runs on a worker thread with a time limit: on timeout the
  # worker is abandoned (it finishes or dies with the game) and we move on.
  $result = [SmokeCapture]::Capture($window, $path, 2000)
  if ($result -eq "timeout") {
    Write-Warning "Screenshot timed out (window froze mid-capture); skipped $(Split-Path -Leaf $path)"
    $script:SkippedScreenshots++
  } elseif ($result -ne "ok") {
    throw "Screenshot failed: $result"
  }
}

if (-not ("SmokeCapture" -as [type])) {
  Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Threading;
public static class SmokeCapture {
  [StructLayout(LayoutKind.Sequential)] struct Rect { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out Rect rect);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
  // "ok", "timeout", or an error text. Runs the whole capture on a background
  // thread so a window that freezes mid-PrintWindow cannot block the caller.
  public static string Capture(IntPtr hWnd, string path, int timeoutMs) {
    string result = "timeout";
    var worker = new Thread(() => {
      try {
        Rect r;
        if (!GetWindowRect(hWnd, out r)) { result = "GetWindowRect failed"; return; }
        int w = r.Right - r.Left, h = r.Bottom - r.Top;
        if (w <= 0 || h <= 0) { result = "window has no drawable area"; return; }
        using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
          bool printed;
          using (var g = Graphics.FromImage(bmp)) {
            IntPtr hdc = g.GetHdc();
            // GDI+ copies the HDC into the bitmap only on ReleaseHdc: saving
            // before it writes an empty, transparent PNG (seen in round 7).
            try { printed = PrintWindow(hWnd, hdc, 2); } finally { g.ReleaseHdc(hdc); }
          }
          if (!printed) { result = "PrintWindow failed"; return; }
          bmp.Save(path, ImageFormat.Png);
        }
        result = "ok";
      } catch (Exception e) { result = e.GetType().Name; }
    });
    worker.IsBackground = true;
    worker.Start();
    return worker.Join(timeoutMs) ? result : "timeout";
  }
}
'@
}

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
public static class SmokeWav {
  // Levels of an OpenAL Soft wave-writer capture: 16-bit PCM or 32-bit float,
  // plain or WAVE_FORMAT_EXTENSIBLE. Sizes come from the file length, so a
  // capture still being written (header not finalised) is readable too.
  public static Dictionary<string, object> Analyze(string path) {
    var r = new Dictionary<string, object>();
    using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
    using (var br = new BinaryReader(fs)) {
      if (new string(br.ReadChars(4)) != "RIFF") throw new InvalidDataException("not RIFF");
      br.ReadUInt32();
      if (new string(br.ReadChars(4)) != "WAVE") throw new InvalidDataException("not WAVE");
      int fmtTag = 0, channels = 0, rate = 0, bits = 0; long dataStart = -1, dataBytes = 0;
      while (fs.Position + 8 <= fs.Length) {
        string id = new string(br.ReadChars(4)); uint size = br.ReadUInt32();
        long next = fs.Position + size + (size & 1);
        if (id == "fmt ") {
          fmtTag = br.ReadUInt16(); channels = br.ReadUInt16(); rate = br.ReadInt32();
          br.ReadInt32(); br.ReadUInt16(); bits = br.ReadUInt16();
          if (fmtTag == 0xFFFE && size >= 40) { br.ReadBytes(8); fmtTag = br.ReadUInt16(); }
        } else if (id == "data") {
          dataStart = fs.Position;
          // A finalised header gives the real size (so trailing LIST/fact
          // chunks are not read as samples); 0 or an overrun means the
          // writer is still running or was killed: use the bytes present.
          long avail = fs.Length - dataStart;
          dataBytes = (size == 0 || size > avail) ? avail : size;
          break;
        }
        fs.Position = next;
      }
      if (dataStart < 0 || channels == 0 || rate == 0) throw new InvalidDataException("no fmt/data chunk");
      bool isFloat = fmtTag == 3;
      if (!(isFloat && bits == 32) && !(fmtTag == 1 && bits == 16))
        throw new InvalidDataException("unsupported sample format " + fmtTag + "/" + bits);
      int bytesPer = bits / 8;
      long frames = dataBytes / (bytesPer * channels);
      fs.Position = dataStart;
      double peak = 0, sumSq = 0; long clipped = 0;
      var chSq = new double[channels];
      int win = Math.Max(1, rate / 10);          // 100 ms windows
      double winSq = 0; int winN = 0; long winIdx = 0;
      var silent = new List<string>(); long silentStart = -1; long silenceCount = 0;
      const double SilentRms = 0.001;            // about -60 dBFS
      var buf = new byte[bytesPer * channels * 4096];
      long done = 0;
      while (done < frames) {
        int want = (int)Math.Min(4096, frames - done);
        int got = fs.Read(buf, 0, want * bytesPer * channels) / (bytesPer * channels);
        if (got <= 0) break;
        for (int f = 0; f < got; f++) {
          double frameSq = 0;
          for (int c = 0; c < channels; c++) {
            int o = (f * channels + c) * bytesPer;
            double s = isFloat ? BitConverter.ToSingle(buf, o) : BitConverter.ToInt16(buf, o) / 32768.0;
            double a = Math.Abs(s);
            if (a > peak) peak = a;
            if (a >= 0.999) clipped++;
            sumSq += s * s; chSq[c] += s * s; frameSq += s * s;
          }
          winSq += frameSq / channels;
          if (++winN == win) {
            bool quiet = Math.Sqrt(winSq / winN) < SilentRms;
            if (quiet && silentStart < 0) silentStart = winIdx;
            if (!quiet && silentStart >= 0) { AddSilence(silent, ref silenceCount, silentStart, winIdx); silentStart = -1; }
            winIdx++; winSq = 0; winN = 0;
          }
        }
        done += got;
      }
      if (silentStart >= 0) AddSilence(silent, ref silenceCount, silentStart, winIdx);
      long n = Math.Max(1, done * channels);
      r["audio_wav_seconds"] = Math.Round((double)done / rate, 2);
      r["audio_sample_rate"] = rate;
      r["audio_channels"] = channels;
      r["audio_format"] = isFloat ? "float32" : "pcm16";
      r["audio_peak"] = Math.Round(peak, 4);
      r["audio_rms"] = Math.Round(Math.Sqrt(sumSq / n), 5);
      var per = new double[channels];
      for (int c = 0; c < channels; c++) per[c] = Math.Round(Math.Sqrt(chSq[c] / Math.Max(1, done)), 5);
      r["audio_channel_rms"] = per;
      r["audio_clipped_samples"] = clipped;
      r["audio_silences_over_2s"] = silent.ToArray();
      r["audio_silences_over_2s_count"] = silenceCount;
    }
    return r;
  }
  static void AddSilence(List<string> list, ref long count, long startWin, long endWin) {
    if (endWin - startWin >= 20) {
      count++;
      if (list.Count < 20) list.Add(string.Format("{0:0.0}-{1:0.0}s", startWin / 10.0, endWin / 10.0));
    }
  }
}
'@

$runStartedAt = Get-Date
$stamp = $runStartedAt.ToString("yyyyMMdd-HHmmss")
$outdir = Join-Path $EngineDir ("smoke-local-" + $stamp)
New-Item -ItemType Directory -Path $outdir | Out-Null
$logPath = Join-Path $outdir "impacto.log"
$configPath = Join-Path $outdir "config.toml"
$quote = [char]34
$arguments = "-g sghd -uc $quote$configPath$quote -ll Debug -lf $quote$logPath$quote"
$wavPath = Join-Path $outdir "audio.wav"
$alsoftKeys = @("ALSOFT_CONF", "ALSOFT_DRIVERS")
$alsoftSaved = @{}
foreach ($k in $alsoftKeys) { $alsoftSaved[$k] = [Environment]::GetEnvironmentVariable($k, "Process") }
if ($Audio -ne "Speakers") {
  # OpenAL Soft (impacto's audio library) reads ALSOFT_CONF; ALSOFT_DRIVERS is a
  # backstop. Set on this script's process only, inherited by the child below.
  $iniPath = Join-Path $outdir "alsoft-smoke.ini"
  $driver = if ($Audio -eq "Capture") { "wave" } else { "null" }
  $ini = "[general]`r`ndrivers=$driver`r`n"
  if ($Audio -eq "Capture") { $ini += "[wave]`r`nfile=" + ($wavPath -replace '\\', '/') + "`r`n" }
  [IO.File]::WriteAllText($iniPath, $ini)
  [Environment]::SetEnvironmentVariable("ALSOFT_CONF", $iniPath, "Process")
  [Environment]::SetEnvironmentVariable("ALSOFT_DRIVERS", $driver, "Process")
}
Write-Host "Starting private Windows smoke test (audio: $Audio). Output: $outdir"
try {
  $proc = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $EngineDir -PassThru
} finally {
  foreach ($k in $alsoftKeys) { [Environment]::SetEnvironmentVariable($k, $alsoftSaved[$k], "Process") }
}
$timer = [System.Diagnostics.Stopwatch]::StartNew()
try {
  $handle = Get-MainWindow $proc
  $titleReadySeconds = Wait-ForLogMarker $logPath `
    "STUB instruction TitleMenu\(type: 1\)|TitleMenu: press start" $timer $TitleWaitSeconds "TitleMenu readiness"
  $proc.Refresh()
  if ($proc.HasExited) { throw "Impacto exited before title input" }

  if ($Screenshots) { Capture-Window $handle (Join-Path $outdir "01-press-enter.png") }
  [void](Send-EnterUntilLogMarker $handle $logPath "TitleMenu: press start" $timer $TitleWaitSeconds "TitleMenu: press start")
  # The menu fades in after press start (SW_TITLEDISPCT counts to 32): give it
  # time so 02 shows the menu, not a half-faded frame.
  if ($Screenshots) { Start-Sleep -Milliseconds 2500; Capture-Window $handle (Join-Path $outdir "02-title-menu.png") }
  [void](Send-EnterUntilLogMarker $handle $logPath "TitleMenu: main menu choice" $timer $GameplayWaitSeconds "START selection")
  $monitor = Start-ProgressMonitor $logPath $timer $handle
  if (!(Wait-WithHangDetection $monitor $timer $GameplayWaitSeconds $HangSeconds)) {
    Write-Warning "No script, dialogue, or VM progress for $($monitor.hangAfterSeconds) seconds; stopping advances"
  }
  $stepsDone = 0
  for ($step = 1; $step -le $AdvanceSteps; $step++) {
    if ($monitor.hangDetected) { break }
    Send-SafeEnter $handle
    $stepsDone = $step
    if ($TestFreezeAfterStep -gt 0 -and $step -eq $TestFreezeAfterStep) {
      Write-Warning "Detector self-test: suspending the game after step $step"
      [void][SmokeFreeze]::NtSuspendProcess($proc.Handle)
      $script:TestFrozen = $true
    }
    # Wait for the requested interval while watching for a stalled log.
    if (!(Wait-WithHangDetection $monitor $timer $AdvanceIntervalSeconds $HangSeconds)) {
      Write-Warning "No script, dialogue, or VM progress for $($monitor.hangAfterSeconds) seconds; stopping advances"
    }
    if ($Screenshots -and $ScreenshotEvery -gt 0 -and ($step % $ScreenshotEvery) -eq 0) {
      Capture-Window $handle (Join-Path $outdir ("04-step-{0:D4}.png" -f $step))
    }
  }
  $proc.Refresh()
  if (!$proc.HasExited -and $Screenshots) {
    Capture-Window $handle (Join-Path $outdir "03-gameplay.png")
  }
  if ($script:TestFrozen -and !$proc.HasExited) {
    # The capture above ran against the frozen window (guard must skip it);
    # resume now so the game can close and finish audio.wav normally.
    [void][SmokeFreeze]::NtResumeProcess($proc.Handle)
    $script:TestFrozen = $false
  }

  $log = if (Test-Path -LiteralPath $logPath) {
    Get-Content -LiteralPath $logPath -Raw
  } else { "" }
  $loadedScripts = [System.Collections.Generic.List[string]]::new()
  foreach ($match in [regex]::Matches($log, 'Loading script\s+"([^"]+)"')) {
    if (!$loadedScripts.Contains($match.Groups[1].Value)) { [void]$loadedScripts.Add($match.Groups[1].Value) }
  }
  $stubCounts = [ordered]@{}
  foreach ($match in [regex]::Matches($log, 'STUB instruction\s+([A-Za-z0-9_]+)')) {
    $name = $match.Groups[1].Value
    if (!$stubCounts.Contains($name)) { $stubCounts[$name] = 0 }
    $stubCounts[$name]++
  }
  $errorCounts = [ordered]@{}
  foreach ($line in ($log -split "`r?`n")) {
    # Log lines look like "ERROR: [time][Channel] message"; the class is the
    # message up to its first digit, capped so it can never carry long text.
    if ($line -match '^\s*(?:ERROR|FATAL)\b[^\[]*(?:\[[^\]]*\])*\s*([^\d]+)') {
      $class = $matches[1].Trim()
      if ($class.Length -gt 80) { $class = $class.Substring(0, 80) }
      if (!$errorCounts.Contains($class)) { $errorCounts[$class] = 0 }
      $errorCounts[$class]++
    }
  }
  $report = [ordered]@{
    "press_start_accepted" = $log.Contains("TitleMenu: press start")
    "start_selected" = $log.Contains("TitleMenu: main menu choice (SW_TITLECUR = 0)")
    "main_script_loaded" = $log.Contains('Loading script "MAIN00.SCX"')
    "first_scene_loaded" = $log.Contains('Loading script "SG00_01.SCX"')
    "missing_movie_events" = ([regex]::Matches($log, "Failed to open movie for playback")).Count
    "unsupported_background_modes" = ([regex]::Matches($log, "Unknown background fade/render mode")).Count
    "phone_stub_events" = ([regex]::Matches($log, "STUB instruction Phone")).Count
    "process_running_at_end" = !$proc.HasExited
    "exit_code_if_exited" = $(if ($proc.HasExited) { $proc.ExitCode } else { $null })
    "title_ready_seconds" = [math]::Round($titleReadySeconds, 3)
    "scripts_loaded" = @($loadedScripts)
    "last_script" = $(if ($loadedScripts.Count -gt 0) { $loadedScripts[$loadedScripts.Count - 1] } else { $null })
    "messages_shown" = ([regex]::Matches($log, 'DialogueText page 0:\s*glyphs=[1-9]\d*')).Count
    "new_stub_counts" = $stubCounts
    "error_counts" = $errorCounts
    "hang_detected" = [bool]$monitor.hangDetected
    "hang_after_seconds" = $monitor.hangAfterSeconds
    "window_hung_at_hang" = $monitor.windowHungAtHang
    "last_log_line_age_seconds" = $monitor.lastLogLineAgeSeconds
    "skipped_screenshots" = $script:SkippedScreenshots
    # > ~1 s: the tool's own sleep overran, so the stall reached beyond the game
    "tool_max_loop_gap_seconds" = $monitor.maxLoopGapSeconds
    "advance_steps_done" = $stepsDone
    # Every long-run freeze in rounds 10-16 was the laptop sleeping on a
    # critical thermal event (System log, Kernel-Power 88 then 42/107), not
    # the engine. Count those events in this run's window so a hang report
    # says so directly. Counts only; null when the log cannot be read.
    "system_sleep_events" = Get-PowerEventCount $runStartedAt 42
    "thermal_events" = Get-PowerEventCount $runStartedAt 88
    "audio_mode" = $Audio
    "run_seconds" = [math]::Round($timer.Elapsed.TotalSeconds, 1)
    "audio_device_errors" = ([regex]::Matches($log, "Could not create OpenAL device|Failed to create OpenAL context")).Count
  }
  if ($Audio -eq "Capture") {
    # Finalise the capture first so the analysis covers the whole run. With
    # -CloseAfter the game is closed here anyway; without it, the report says
    # the capture is partial (the game keeps running and writing).
    $report["audio_capture_complete"] = [bool]($CloseAfter -or $proc.HasExited)
    if ($CloseAfter -and !$proc.HasExited) {
      [void]$proc.CloseMainWindow()
      if (!$proc.WaitForExit(3000)) { Stop-Process -Id $proc.Id -Force }
      [void]$proc.WaitForExit(3000)
    }
    if (Test-Path -LiteralPath $wavPath) {
      try {
        foreach ($kv in [SmokeWav]::Analyze($wavPath).GetEnumerator()) { $report[$kv.Key] = $kv.Value }
      } catch { $report["audio_capture_error"] = $_.Exception.Message }
    } else {
      $report["audio_capture_error"] = "no audio.wav: OpenAL Soft did not use the wave writer"
    }
  }
  $report | ConvertTo-Json | Write-Host
  Write-Host "Private logs and screenshots (if enabled) stay in $outdir"
  if (!$report["first_scene_loaded"]) {
    Write-Warning "Story-scene load not confirmed: do not approve the gameplay change yet"
  }
}
finally {
  # Never leave a self-test-suspended game behind, whatever threw above.
  if ($script:TestFrozen -and $proc -and !$proc.HasExited) {
    [void][SmokeFreeze]::NtResumeProcess($proc.Handle)
    $script:TestFrozen = $false
  }
  if ($CloseAfter -and $proc -and !$proc.HasExited) {
    [void]$proc.CloseMainWindow()
    if (!$proc.WaitForExit(3000)) { Stop-Process -Id $proc.Id -Force }
  }
}
