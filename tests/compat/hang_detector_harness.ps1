# Proves tools/smoke_hang_detector.ps1 against fakes whose answer is known,
# without the game: a log that keeps progressing, a silent log, a log that only
# gets StallHeartbeat lines, plain VM lines, and a real window whose UI thread
# freezes. Windows PowerShell 5.1. Prints one PASS/FAIL line per case and
# exits 1 on any failure.
param([double]$HangSeconds = 3)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "..\..\tools\smoke_hang_detector.ps1")

$work = Join-Path ([System.IO.Path]::GetTempPath()) ("hangharness-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null
$failures = 0
function Report([string]$name, [bool]$ok, [string]$detail) {
  Write-Host ("{0} {1}: {2}" -f $(if ($ok) { "PASS" } else { "FAIL" }), $name, $detail)
  if (!$ok) { $script:failures++ }
}

# Background writer: appends $line every $everyMs for $count lines.
function Start-LogWriter([string]$path, [string]$line, [int]$everyMs, [int]$count) {
  $cmd = "for (`$i=0; `$i -lt $count; `$i++) { Start-Sleep -Milliseconds $everyMs; " +
         "[System.IO.File]::AppendAllText('$path', '$line' + [char]10) }"
  Start-Process powershell -ArgumentList @("-NoProfile", "-Command", $cmd) -WindowStyle Hidden -PassThru
}

function Invoke-Case([string]$name, [string]$line, [double]$runSeconds,
                     [bool]$expectHang, [IntPtr]$window = [IntPtr]::Zero) {
  $log = Join-Path $work "$name.log"
  [System.IO.File]::WriteAllText($log, "INFO: [t][General] start`n")
  $writer = if ($line) { Start-LogWriter $log $line 700 100 } else { $null }
  try {
    Start-Sleep -Milliseconds 1500  # let the writer process start
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $monitor = Start-ProgressMonitor $log $timer $window
    $ok = Wait-WithHangDetection $monitor $timer $runSeconds $HangSeconds
    $elapsed = $timer.Elapsed.TotalSeconds
    if ($expectHang) {
      # Must fire, and on time: within 0.75 s of the threshold.
      $onTime = !$ok -and $monitor.hangDetected -and $elapsed -le ($HangSeconds + 0.75)
      Report $name $onTime ("hang={0} after={1}s elapsed={2:N2}s windowHung={3} logAge={4}" -f
        $monitor.hangDetected, $monitor.hangAfterSeconds, $elapsed, $monitor.windowHungAtHang,
        $monitor.lastLogLineAgeSeconds)
      return $monitor
    }
    Report $name ($ok -and !$monitor.hangDetected) ("hang={0} over {1:N1}s" -f $monitor.hangDetected, $elapsed)
    return $monitor
  } finally {
    Stop-Helper $writer
  }
}

# Kill a helper process and wait for it to be gone, so nothing leaks.
function Stop-Helper($p) {
  if (!$p) { return }
  try {
    if (!$p.HasExited) { $p.Kill() }
    if (!$p.WaitForExit(5000)) { Report "cleanup" $false "helper pid $($p.Id) did not exit" }
  } finally { $p.Dispose() }
}

$long = [math]::Max(6, $HangSeconds * 2.5)
[void](Invoke-Case "dialogue-progress" "DEBUG: [t][Render] DialogueText page 0: glyphs=5" $long $false)
[void](Invoke-Case "vm-progress" "DEBUG: [t][VM] Script 3 loaded" $long $false)
[void](Invoke-Case "silent-log" $null $long $true)
$hb = Invoke-Case "heartbeat-only" "DEBUG: [t][VM] StallHeartbeat threads=[id=0]" $long $true
if ($hb.hangDetected) {
  Report "heartbeat-only-log-is-alive" ($hb.lastLogLineAgeSeconds -lt 2) "lastLogLineAge=$($hb.lastLogLineAgeSeconds)s (log still written: script wait, not frozen loop)"
}

# A real window whose UI thread stops pumping messages 1.5 s after it opens.
$probeCmd = @'
Add-Type -AssemblyName System.Windows.Forms
$f = New-Object System.Windows.Forms.Form
$f.Text = "hang-harness-probe"; $f.ShowInTaskbar = $false
$f.StartPosition = "Manual"; $f.Location = New-Object System.Drawing.Point(-2000, -2000)
$t = New-Object System.Windows.Forms.Timer
$t.Interval = 1500
# Busy loop, not Start-Sleep: an STA wait still pumps sent messages, so the
# window would keep answering. A spinning loop is a real frozen game loop.
$t.add_Tick({ $t.Stop(); $end = [DateTime]::UtcNow.AddSeconds(40); while ([DateTime]::UtcNow -lt $end) { } })
$f.add_Shown({ [System.IO.File]::WriteAllText("HANDLE_FILE", [string]$f.Handle.ToInt64()); $t.Start() })
[System.Windows.Forms.Application]::Run($f)
'@
# The probe reports its own HWND: an off-screen, taskbar-less form has no
# MainWindowHandle, and window lookups by title are not reliable here.
$handleFile = Join-Path $work "probe.hwnd"
$probeCmd = $probeCmd.Replace("HANDLE_FILE", $handleFile)
# -EncodedCommand: a multi-line script with quotes does not survive -Command.
$encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($probeCmd))
$probe = Start-Process powershell -ArgumentList @("-NoProfile", "-EncodedCommand", $encoded) -PassThru
try {
  $handle = [IntPtr]::Zero
  for ($i = 0; $i -lt 80 -and $handle -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 250
    if (Test-Path -LiteralPath $handleFile) {
      $text = [System.IO.File]::ReadAllText($handleFile)
      if ($text) { $handle = [IntPtr]::new([int64]$text) }
    }
  }
  if ($handle -eq [IntPtr]::Zero) { throw "probe window did not appear" }
  $beforeOk = Test-WindowResponding $handle
  Start-Sleep -Milliseconds 2500   # the probe is frozen now (it freezes 1.5 s after showing)
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  $afterOk = Test-WindowResponding $handle
  $checkMs = $sw.ElapsedMilliseconds
  Report "window-check" ($beforeOk -and !$afterOk -and $checkMs -lt 1500) "responding before=$beforeOk after=$afterOk check took ${checkMs}ms"
  $m = Invoke-Case "frozen-window" $null $long $true $handle
  Report "frozen-window-flagged" ($m.windowHungAtHang -eq $true) "windowHungAtHang=$($m.windowHungAtHang)"
} finally {
  Stop-Helper $probe
  try { Remove-Item -Recurse -Force $work -ErrorAction Stop }
  catch { Report "cleanup" $false "temp dir not removed: $($_.Exception.GetType().Name)" }
}

if ($failures) { "FAILED: $failures"; exit 1 }
"ALL PASS"
exit 0
