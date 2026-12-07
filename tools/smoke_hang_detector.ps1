# Hang detector for tools/sghd_windows_smoke.ps1 (dot-sourced). Kept in its
# own file so tests/compat/hang_detector_harness.ps1 can prove it against
# fake logs and a deliberately frozen window, without the game.
#
# Progress = a new script load, dialogue page, or VM log line. StallHeartbeat
# lines are NOT progress: the engine writes them every 5 s precisely while
# nothing else happens, so counting them would hide every script-level wait.

if (-not ("SmokeHangCheck" -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SmokeHangCheck {
  const uint WM_NULL = 0x0000;
  const uint SMTO_ABORTIFHUNG = 0x0002;
  [DllImport("user32.dll", SetLastError = true)]
  static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam,
      IntPtr lParam, uint flags, uint timeoutMs, out UIntPtr result);
  [DllImport("user32.dll")] public static extern bool IsHungAppWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hWnd);
  // True when the window's thread pumps a WM_NULL within timeoutMs. Unlike
  // IsHungAppWindow (5 s of no pumping), this notices a frozen loop at once.
  public static bool Responds(IntPtr hWnd, uint timeoutMs) {
    if (hWnd == IntPtr.Zero || !IsWindow(hWnd)) return false;
    UIntPtr ignored;
    return SendMessageTimeout(hWnd, WM_NULL, UIntPtr.Zero, IntPtr.Zero,
        SMTO_ABORTIFHUNG, timeoutMs, out ignored) != IntPtr.Zero;
  }
}
'@
}

function Test-WindowResponding([IntPtr]$window, [int]$timeoutMs = 500) {
  if ($window -eq [IntPtr]::Zero) { return $true }  # no window to judge
  return [SmokeHangCheck]::Responds($window, [uint32]$timeoutMs)
}

# Incremental: reads only the bytes appended since the last call (whole lines
# only), so long runs do not re-parse the growing log every 250 ms.
function Update-ProgressCounts($monitor) {
  if (!(Test-Path -LiteralPath $monitor.path)) { return }
  $stream = [System.IO.File]::Open($monitor.path, [System.IO.FileMode]::Open,
    [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete)
  try {
    if ($stream.Length -le $monitor.offset) { return }
    [void]$stream.Seek($monitor.offset, [System.IO.SeekOrigin]::Begin)
    $buffer = New-Object byte[] ($stream.Length - $monitor.offset)
    $read = $stream.Read($buffer, 0, $buffer.Length)
  } finally { $stream.Dispose() }
  $lastNewline = [Array]::LastIndexOf($buffer, [byte]10, $read - 1)
  if ($lastNewline -lt 0) { return }
  $chunk = [System.Text.Encoding]::UTF8.GetString($buffer, 0, $lastNewline + 1)
  $monitor.offset += $lastNewline + 1
  $monitor.lastLogSeconds = $monitor.timer.Elapsed.TotalSeconds
  $monitor.counts.loading += ([regex]::Matches($chunk, 'Loading script')).Count
  $monitor.counts.dialogue += ([regex]::Matches($chunk, 'DialogueText page')).Count
  $monitor.counts.vm += ([regex]::Matches($chunk, '(?m)^(?!.*StallHeartbeat).*\[VM\].*$')).Count
}

function Get-ProgressSnapshot($monitor) {
  Update-ProgressCounts $monitor
  [pscustomobject]@{
    loading = $monitor.counts.loading
    dialogue = $monitor.counts.dialogue
    vm = $monitor.counts.vm
  }
}

function Start-ProgressMonitor([string]$path, [System.Diagnostics.Stopwatch]$timer,
                               [IntPtr]$window = [IntPtr]::Zero) {
  $now = $timer.Elapsed.TotalSeconds
  $monitor = [pscustomobject]@{ path = $path; offset = [long]0; timer = $timer
    window = $window
    counts = [pscustomobject]@{ loading = 0; dialogue = 0; vm = 0 }; last = $null
    lastProgressSeconds = $now; lastLogSeconds = $now; hangDetected = $false
    hangAfterSeconds = $null; windowHungAtHang = $null; lastLogLineAgeSeconds = $null
    maxLoopGapSeconds = 0.0 }
  $monitor.last = Get-ProgressSnapshot $monitor
  $monitor
}

# Returns $false once there has been no progress for $hangSeconds. The loop
# only reads the log and polls the window with a 500 ms timeout, so a frozen
# game can never block it.
function Wait-WithHangDetection($monitor, [System.Diagnostics.Stopwatch]$timer,
                                 [double]$seconds, [double]$hangSeconds) {
  $deadline = $timer.Elapsed.TotalSeconds + $seconds
  while ($timer.Elapsed.TotalSeconds -lt $deadline) {
    $current = Get-ProgressSnapshot $monitor
    if (($current.loading -gt $monitor.last.loading) -or
        ($current.dialogue -gt $monitor.last.dialogue) -or
        ($current.vm -gt $monitor.last.vm)) {
      $monitor.last = $current
      $monitor.lastProgressSeconds = $timer.Elapsed.TotalSeconds
    }
    $now = $timer.Elapsed.TotalSeconds
    if (($now - $monitor.lastProgressSeconds) -ge $hangSeconds) {
      $monitor.hangDetected = $true
      $monitor.hangAfterSeconds = [math]::Round($now - $monitor.lastProgressSeconds, 3)
      $monitor.lastLogLineAgeSeconds = [math]::Round($now - $monitor.lastLogSeconds, 3)
      # true: the engine loop itself is frozen; false: it runs but the script waits
      $monitor.windowHungAtHang = !(Test-WindowResponding $monitor.window)
      return $false
    }
    $remaining = [math]::Max(1, [int][math]::Min(250, ($deadline - $now) * 1000))
    # Times only the sleep (not the log read): a <= 250 ms sleep that takes
    # seconds means this tool's own thread was not scheduled. Together with a
    # silent game log it points at a process/system-wide stall (e.g. memory
    # pressure); it does not prove it on its own.
    $sleepStart = $timer.Elapsed.TotalSeconds
    Start-Sleep -Milliseconds $remaining
    $overrun = ($timer.Elapsed.TotalSeconds - $sleepStart) - ($remaining / 1000.0)
    if ($overrun -gt $monitor.maxLoopGapSeconds) { $monitor.maxLoopGapSeconds = [math]::Round($overrun, 3) }
  }
  return !$monitor.hangDetected
}
