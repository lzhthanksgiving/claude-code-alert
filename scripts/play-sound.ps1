# play-sound.ps1
# Plays audio via WMPlayer COM (applies -Volume to both .wav and .mp3).
# SoundPlayer is kept only as a no-volume fallback for .wav when WMPlayer is unavailable.

param(
    [Parameter(Mandatory = $true)]
    [string]$Sound,
    [double]$Volume = 1.0
)

$ErrorActionPreference = 'Stop'

# Debug logging
$logDir = Join-Path $env:TEMP 'claude-code-alert'
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
$logFile = Join-Path $logDir 'play-debug.log'
$nowStr = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
"[$nowStr] START: Sound=$Sound, Exists=$(Test-Path $Sound)" | Out-File -Append -FilePath $logFile -Encoding utf8

# Primary path: WMPlayer (supports -Volume for both .wav and .mp3).
# Known issue: on some systems WMPlayer.OCX loads but never actually enters the
# "Playing" state (stuck at playState 9 = Transitioning) and stays silent, while
# NOT throwing. We detect that and fall back to SoundPlayer for .wav (reliable).
try {
    $wp = New-Object -ComObject WMPlayer.OCX
    $wp.settings.volume = [int]($Volume * 100)
    $wp.URL = $Sound
    $wp.controls.play()

    # Wait up to ~1.5s for it to actually start playing (state 3) or finish (8/1).
    $playing = $false
    for ($i = 0; $i -lt 10; $i++) {
        Start-Sleep -Milliseconds 150
        $st = $wp.playState
        if ($st -eq 3 -or $st -eq 8 -or $st -eq 1) { $playing = $true; break }
    }
    if (-not $playing) {
        # WMPlayer present but silent -> treat as failure so we fall back.
        try { $wp.controls.stop() } catch { }
        [System.Runtime.Interopservices.Marshal]::ReleaseComObject($wp) | Out-Null
        throw "WMPlayer stuck (playState=$($wp.playState)), not playing"
    }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 20) {
        $state = $wp.playState
        if ($state -eq 8 -or $state -eq 1) { break }
        Start-Sleep -Milliseconds 200
    }
    $wp.controls.stop()
    [System.Runtime.Interopservices.Marshal]::ReleaseComObject($wp) | Out-Null
    $nowStr = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    "[$nowStr] WMPlayer OK (playState=$state, $([math]::Round($sw.Elapsed.TotalSeconds,2))s)" | Out-File -Append -FilePath $logFile -Encoding utf8
}
catch {
    $nowStr = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    "[$nowStr] WMPlayer FAILED: $($_.Exception.Message)" | Out-File -Append -FilePath $logFile -Encoding utf8
    # Fallback: SoundPlayer for .wav (reliable, no volume control), else a system sound
    if ($Sound -match '\.wav$') {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $sp = New-Object System.Media.SoundPlayer $Sound
            $sp.PlaySync()
            "[$nowStr] SoundPlayer fallback OK" | Out-File -Append -FilePath $logFile -Encoding utf8
        }
        catch {
            [System.Media.SystemSounds]::Exclamation.Play()
            "[$nowStr] SoundPlayer fallback FAILED -> SystemSounds" | Out-File -Append -FilePath $logFile -Encoding utf8
        }
    }
    else {
        [System.Media.SystemSounds]::Exclamation.Play()
    }
}
