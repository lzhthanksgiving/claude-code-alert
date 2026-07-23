# play-sound.ps1
# Reliable audio playback that does NOT depend on the fragile WMPlayer.OCX.
#
# Strategy:
#   - .wav            -> System.Media.SoundPlayer (in-process, instant, reliable,
#                        but SoundPlayer ignores volume -- accepted trade-off).
#   - other (.mp3...) -> ffmpeg transcode to a temp .wav with -af volume applied,
#                        then SoundPlayer (so the volume slider is honoured).
#   - WMPlayer.OCX    -> only a last-resort fallback when ffmpeg is unavailable.
#
# Background: WMPlayer.OCX frequently loads but never enters the Playing state on
# many machines (stuck at playState 9, silent, no exception), which is why MP3
# used to play nothing. We now bypass it entirely for normal playback.

param(
    [Parameter(Mandatory = $true)]
    [string]$Sound,
    [double]$Volume = 1.0
)

# WMPlayer.OCX is a single-threaded apartment (STA) COM component. If it is ever
# used as a fallback it must run under -STA or it silently hangs. Relaunch under
# -STA when needed.
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $psi.WindowStyle = 'Hidden'
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`" -Sound `"$Sound`" -Volume $Volume"
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.WaitForExit()
    exit $p.ExitCode
}

$ErrorActionPreference = 'Stop'

# ---- debug logging ----
$logDir = Join-Path $env:TEMP 'claude-code-alert'
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
$logFile = Join-Path $logDir 'play-debug.log'
function Log($m) { "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $m" | Out-File -Append -FilePath $logFile -Encoding utf8 }

Log "START: Sound=$Sound, Exists=$(Test-Path $Sound)"

# ---- locate ffmpeg (prefer a bundled copy next to this script) ----
$ffmpeg = $null
$fp = Join-Path $PSScriptRoot 'ffmpeg.exe'
if (Test-Path $fp) { $ffmpeg = $fp }
else {
    $c = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
    if ($c) { $ffmpeg = $c.Source }
}

function Play-WavFile($wav) {
    Add-Type -AssemblyName System.Windows.Forms
    $sp = New-Object System.Media.SoundPlayer $wav
    $sp.PlaySync()
}

# Last-resort fallback: WMPlayer (only meaningful where it actually works),
# otherwise a system sound cue.
function Play-WithFallback($path) {
    try {
        $wp = New-Object -ComObject WMPlayer.OCX
        $wp.settings.volume = [int]($Volume * 100)
        $wp.URL = $path
        $wp.controls.play()
        $ok = $false
        for ($i = 0; $i -lt 10; $i++) {
            Start-Sleep -Milliseconds 150
            $st = $wp.playState
            if ($st -eq 3 -or $st -eq 8 -or $st -eq 1) { $ok = $true; break }
        }
        if (-not $ok) { throw "WMPlayer stuck (playState=$($wp.playState))" }
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        while ($sw.Elapsed.TotalSeconds -lt 20) {
            $s = $wp.playState
            if ($s -eq 8 -or $s -eq 1) { break }
            Start-Sleep -Milliseconds 200
        }
        $wp.controls.stop()
        [System.Runtime.Interopservices.Marshal]::ReleaseComObject($wp) | Out-Null
        Log "WMPlayer OK (fallback)"
    }
    catch {
        Log "WMPlayer FAILED: $($_.Exception.Message)"
        if ($path -match '\.wav$') {
            try { Play-WavFile $path; Log "SoundPlayer fallback OK" }
            catch { [System.Media.SystemSounds]::Exclamation.Play(); Log "SoundPlayer fallback FAILED -> SystemSounds" }
        }
        else {
            [System.Media.SystemSounds]::Exclamation.Play()
        }
    }
}

if (-not (Test-Path $Sound)) {
    Log "FILE MISSING: $Sound"
    [System.Media.SystemSounds]::Hand.Play()
    exit 1
}

# WAV: play directly via SoundPlayer (instant, reliable; volume not applied).
if ($Sound -match '\.wav$') {
    try { Play-WavFile $Sound; Log "SoundPlayer OK (wav)" }
    catch { Play-WithFallback $Sound }
    exit 0
}

# Non-WAV (e.g. .mp3): transcode with ffmpeg (apply volume) then SoundPlayer.
if ($ffmpeg -and (Test-Path $ffmpeg)) {
    $tmp = Join-Path $env:TEMP ('cc_alert_' + [guid]::NewGuid().ToString('N') + '.wav')
    $vol = [math]::Max(0.0, [math]::Min(1.0, $Volume))
    try {
        # IMPORTANT: use the call operator (&) instead of Start-Process -ArgumentList.
        # PowerShell 5.1 does NOT auto-quote ArgumentList array elements that contain
        # spaces, so a path like "C:\Music\周杰伦 - 兰亭序.mp3" got split into two args
        # and ffmpeg failed with exit -2. The call operator quotes such paths correctly.
        & $ffmpeg -hide_banner -loglevel error -y -i $Sound -af "volume=$vol" -ar 44100 -ac 2 -f wav $tmp
        if ($LASTEXITCODE -eq 0 -and (Test-Path $tmp)) {
            Play-WavFile $tmp
            Log "ffmpeg+SoundPlayer OK (vol=$vol)"
        }
        else {
            throw "ffmpeg exit $LASTEXITCODE"
        }
    }
    catch {
        Log "ffmpeg FAILED: $($_.Exception.Message) -> WMPlayer fallback"
        Play-WithFallback $Sound
    }
    finally {
        if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    }
    exit 0
}

# No ffmpeg available: legacy WMPlayer path.
Play-WithFallback $Sound
