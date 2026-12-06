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
  [ValidateRange(0, 100)][int]$AdvanceSteps = 0,
  [ValidateRange(0, 3600)][double]$AdvanceIntervalSeconds = 1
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
    $retryAt = [Math]::Min($deadline, $timer.Elapsed.TotalSeconds + 1.5)
    while ($timer.Elapsed.TotalSeconds -lt $retryAt) {
      if ((Read-Log $path) -match $pattern) { return $timer.Elapsed.TotalSeconds }
      Start-Sleep -Milliseconds 250
    }
  }
  throw "Timed out waiting for $description"
}

function Capture-Window([IntPtr]$window, [string]$path) {
  $rect = New-Object ImpactoWindow+Rect
  if (![ImpactoWindow]::GetWindowRect($window, [ref]$rect)) { throw "GetWindowRect failed" }
  $width = $rect.Right - $rect.Left
  $height = $rect.Bottom - $rect.Top
  if ($width -le 0 -or $height -le 0) { throw "Impacto window has no drawable area" }
  $bitmap = New-Object System.Drawing.Bitmap($width, $height,
                                              [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $hdc = $graphics.GetHdc()
  try {
    try {
      if (![ImpactoWindow]::PrintWindow($window, $hdc, 2)) { throw "PrintWindow failed" }
    } finally {
      # GDI+ copies the HDC contents into the bitmap only on ReleaseHdc: saving
      # before it writes an empty, fully transparent PNG (seen in round 7).
      $graphics.ReleaseHdc($hdc)
      $graphics.Dispose()
    }
    $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  } finally {
    $bitmap.Dispose()
  }
}

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$outdir = Join-Path $EngineDir ("smoke-local-" + $stamp)
New-Item -ItemType Directory -Path $outdir | Out-Null
$logPath = Join-Path $outdir "impacto.log"
$configPath = Join-Path $outdir "config.toml"
$quote = [char]34
$arguments = "-g sghd -uc $quote$configPath$quote -ll Debug -lf $quote$logPath$quote"
Write-Host "Starting private Windows smoke test. Output: $outdir"
$proc = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $EngineDir -PassThru
$timer = [System.Diagnostics.Stopwatch]::StartNew()
try {
  $handle = Get-MainWindow $proc
  $titleReadySeconds = Wait-ForLogMarker $logPath `
    "STUB instruction TitleMenu\(type: 1\)|TitleMenu: press start" $timer $TitleWaitSeconds "TitleMenu readiness"
  $proc.Refresh()
  if ($proc.HasExited) { throw "Impacto exited before title input" }

  if ($Screenshots) { Capture-Window $handle (Join-Path $outdir "01-press-enter.png") }
  [void](Send-EnterUntilLogMarker $handle $logPath "TitleMenu: press start" $timer $TitleWaitSeconds "TitleMenu: press start")
  if ($Screenshots) { Capture-Window $handle (Join-Path $outdir "02-title-menu.png") }
  [void](Send-EnterUntilLogMarker $handle $logPath "TitleMenu: main menu choice" $timer $GameplayWaitSeconds "START selection")
  Start-Sleep -Seconds $GameplayWaitSeconds
  for ($step = 1; $step -le $AdvanceSteps; $step++) {
    Send-SafeEnter $handle
    # PS 5.1 Start-Sleep -Seconds takes an int: use milliseconds for fractions.
    # Capture after the wait so the new line has had time to type out.
    Start-Sleep -Milliseconds ([int][Math]::Round($AdvanceIntervalSeconds * 1000))
    if ($Screenshots) { Capture-Window $handle (Join-Path $outdir ("04-step-{0:D2}.png" -f $step)) }
  }
  $proc.Refresh()
  if (!$proc.HasExited -and $Screenshots) {
    Capture-Window $handle (Join-Path $outdir "03-gameplay.png")
  }

  $log = if (Test-Path -LiteralPath $logPath) {
    Get-Content -LiteralPath $logPath -Raw
  } else { "" }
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
  }
  $report | ConvertTo-Json | Write-Host
  Write-Host "Private logs and screenshots (if enabled) stay in $outdir"
  if (!$report["first_scene_loaded"]) {
    Write-Warning "Story-scene load not confirmed: do not approve the gameplay change yet"
  }
}
finally {
  if ($CloseAfter -and $proc -and !$proc.HasExited) {
    [void]$proc.CloseMainWindow()
    if (!$proc.WaitForExit(3000)) { Stop-Process -Id $proc.Id -Force }
  }
}
