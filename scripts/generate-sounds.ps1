# generate-sounds.ps1
# PCM WAV synthesizer - generates 5 built-in alert sound effects.
# Usage: .\generate-sounds.ps1 [-Force] [-OutputDir <path>]

param(
    [string]$OutputDir,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

# Determine output directory
if (-not $OutputDir) {
    $root = $env:CLAUDE_PLUGIN_ROOT
    if (-not $root) { $root = Split-Path -Parent $PSScriptRoot }
    $OutputDir = Join-Path $root 'sounds'
}
if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null }

# WAV constants
$SampleRate = 44100
$BitsPerSample = 16
$MaxAmplitude = 32767  # max Int16 value

function Write-WavFile {
    param(
        [string]$FilePath,
        [float[]]$Samples    # normalized samples, range -1.0 to 1.0
    )
    if (-not $Force -and (Test-Path $FilePath)) {
        Write-Host "Skip (exists): $FilePath"
        return
    }

    $numSamples = $Samples.Count
    $dataSize = $numSamples * 2  # 16-bit = 2 bytes per sample
    $fileSize = 36 + $dataSize

    $fs = [System.IO.FileStream]::new($FilePath, [System.IO.FileMode]::Create)
    $bw = [System.IO.BinaryWriter]::new($fs)

    # RIFF header
    $bw.Write([char[]]"RIFF")
    $bw.Write([int]$fileSize)
    $bw.Write([char[]]"WAVE")

    # fmt chunk (16 bytes)
    $bw.Write([char[]]"fmt ")
    $bw.Write([int]16)               # chunk size
    $bw.Write([int16]1)              # PCM format
    $bw.Write([int16]1)              # mono
    $bw.Write([int]$SampleRate)
    $bw.Write([int]($SampleRate * 2))  # byte rate
    $bw.Write([int16]2)              # block align
    $bw.Write([int16]$BitsPerSample)

    # data chunk
    $bw.Write([char[]]"data")
    $bw.Write([int]$dataSize)

    foreach ($s in $Samples) {
        $raw = $s * $MaxAmplitude
        if ($raw -gt 32767) { $raw = 32767 }
        if ($raw -lt -32768) { $raw = -32768 }
        $val = [int16]$raw
        $bw.Write([int16]$val)
    }

    $bw.Close()
    $fs.Close()
    Write-Host "Generated: $FilePath ($numSamples samples, $([math]::Round($numSamples / $SampleRate, 2))s)"
}

function New-SineSamples {
    param([float]$Frequency, [float]$Duration, [float]$Amplitude = 0.5)
    $n = [int]($SampleRate * $Duration)
    $samples = [float[]]::new($n)
    for ($i = 0; $i -lt $n; $i++) {
        $t = $i / $SampleRate
        $samples[$i] = $Amplitude * [math]::Sin(2 * [math]::PI * $Frequency * $t)
    }
    return $samples
}

function Add-Envelope {
    param([float[]]$Samples, [float]$Attack = 0.01, [float]$Decay = 0.05)
    $n = $Samples.Count
    $attackSamples = [int]($SampleRate * $Attack)
    $decaySamples = [int]($SampleRate * $Decay)
    for ($i = 0; $i -lt $n; $i++) {
        $env = 1.0
        if ($i -lt $attackSamples) {
            $env = $i / $attackSamples
        }
        if ($i -gt ($n - $decaySamples)) {
            $env = [math]::Max(0, ($n - $i) / $decaySamples)
        }
        $Samples[$i] *= $env
    }
    return $Samples
}

function Mix-Samples {
    param([float[][]]$Tracks)
    $maxLen = ($Tracks | ForEach-Object { $_.Count } | Measure-Object -Maximum).Maximum
    $mixed = [float[]]::new($maxLen)
    foreach ($track in $Tracks) {
        for ($i = 0; $i -lt $track.Count; $i++) {
            $mixed[$i] += $track[$i]
        }
    }
    $max = ($mixed | Measure-Object -Maximum).Maximum
    $maxAbs = [math]::Max([math]::Abs($max), [math]::Abs(($mixed | Measure-Object -Minimum).Minimum))
    if ($maxAbs -gt 0) {
        for ($i = 0; $i -lt $maxLen; $i++) {
            $mixed[$i] /= $maxAbs
        }
    }
    return $mixed
}

# ========== Sound 1: Permission (gentle ding, 880Hz, 250ms) ==========
Write-Host "Generating permission.wav..."
$s = New-SineSamples -Frequency 880 -Duration 0.25 -Amplitude 0.6
$s = Add-Envelope -Samples $s -Attack 0.02 -Decay 0.06
Write-WavFile -FilePath (Join-Path $OutputDir 'permission.wav') -Samples $s

# ========== Sound 2: Complete (ascending two-tone: 660Hz + 880Hz, ~400ms) ==========
Write-Host "Generating complete.wav..."
$tone1 = New-SineSamples -Frequency 660 -Duration 0.15 -Amplitude 0.6
$tone1 = Add-Envelope -Samples $tone1 -Attack 0.01 -Decay 0.03
$gap = [float[]]::new([int]($SampleRate * 0.05))  # 50ms silence
$tone2 = New-SineSamples -Frequency 880 -Duration 0.20 -Amplitude 0.7
$tone2 = Add-Envelope -Samples $tone2 -Attack 0.01 -Decay 0.05
$combined = @($tone1) + @($gap) + @($tone2)
Write-WavFile -FilePath (Join-Path $OutputDir 'complete.wav') -Samples $combined

# ========== Sound 3: Error (descending buzz: 600->200Hz sweep + 3rd harmonic, 450ms) ==========
Write-Host "Generating error.wav..."
$dur = 0.45
$n = [int]($SampleRate * $dur)
$errSamples = [float[]]::new($n)
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $SampleRate
    $ratio = $t / $dur
    $freq = 600 - (400 * $ratio)  # 600Hz -> 200Hz
    $val = 0.5 * [math]::Sin(2 * [math]::PI * $freq * $t)
    $val += 0.2 * [math]::Sin(2 * [math]::PI * $freq * 3 * $t)  # 3rd harmonic
    $errSamples[$i] = $val
}
$errSamples = Add-Envelope -Samples $errSamples -Attack 0.005 -Decay 0.08
# Normalize
$maxVal = ($errSamples | Measure-Object -Maximum).Maximum
$minVal = ($errSamples | Measure-Object -Minimum).Minimum
$maxAbs = [math]::Max([math]::Abs($maxVal), [math]::Abs($minVal))
if ($maxAbs -gt 0) {
    for ($i = 0; $i -lt $n; $i++) { $errSamples[$i] = $errSamples[$i] / $maxAbs * 0.7 }
}
Write-WavFile -FilePath (Join-Path $OutputDir 'error.wav') -Samples $errSamples

# ========== Sound 4: Idle (gentle two-note "ready" chime, rising, ~270ms) ==========
Write-Host "Generating idle.wav..."
$t1 = New-SineSamples -Frequency 784 -Duration 0.10 -Amplitude 0.5
$t1 = Add-Envelope -Samples $t1 -Attack 0.005 -Decay 0.03
$gap = [float[]]::new([int]($SampleRate * 0.03))  # 30ms silence
$t2 = New-SineSamples -Frequency 1047 -Duration 0.14 -Amplitude 0.6
$t2 = Add-Envelope -Samples $t2 -Attack 0.005 -Decay 0.04
$idleSamples = @($t1) + @($gap) + @($t2)
Write-WavFile -FilePath (Join-Path $OutputDir 'idle.wav') -Samples $idleSamples

# ========== Sound 5: Stuck (three urgent beeps, 880Hz, 750ms total) ==========
Write-Host "Generating stuck.wav..."
$beep = New-SineSamples -Frequency 880 -Duration 0.10 -Amplitude 0.7
$beep = Add-Envelope -Samples $beep -Attack 0.002 -Decay 0.02
$silence = [float[]]::new([int]($SampleRate * 0.15))
$trailing = [float[]]::new([int]($SampleRate * 0.15))
$stuckSamples = @($beep) + @($silence) + @($beep) + @($silence) + @($beep) + @($trailing)
Write-WavFile -FilePath (Join-Path $OutputDir 'stuck.wav') -Samples $stuckSamples

Write-Host ""
Write-Host "All sounds generated in: $OutputDir"
Write-Host "Files: permission.wav, complete.wav, error.wav, idle.wav, stuck.wav"
