# play-sound.ps1
# 简单可靠的播放器（v3：改用 NAudio 进程内解码，彻底去掉 ffmpeg）。
#
# 播放策略：
#   用 NAudio.Wave.AudioFileReader（同时支持 .wav / .mp3，自带 Volume 属性）
#   + NAudio.Wave.WaveOutEvent 播放。不再调用外部 ffmpeg.exe、不转码、不写临时文件，
#   因此非默认（MP3）提示音播放也几乎即时（与默认 WAV 一样快）。
#
# 依赖：$PSScriptRoot\NAudio.dll（已随插件打包，NAudio 1.10 net35，匹配 .NET Framework / PS 5.1）。
#
# 约定：由 claude-alert.ps1 / watchdog.ps1 / GUI 以 -Sound <路径> -Volume <0~1> 调用。
# 调用方一律通过 -EncodedCommand 把整条命令以 base64(UTF-16) 传给 powershell.exe，
# 因此中文 / 特殊字符路径原样无损。
#
# 调试：每次调用都会往 $env:TEMP/claude-code-alert/play-debug.log 追加日志。

param(
    [Parameter(Mandatory = $true)]
    [string]$Sound,
    [double]$Volume = 1.0
)

$ErrorActionPreference = 'Stop'

# ---- 调试日志 ----
$logDir = Join-Path $env:TEMP 'claude-code-alert'
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
$debugLog = Join-Path $logDir 'play-debug.log'
function Log($m) {
    $t = (Get-Date).ToString('HH:mm:ss')
    "[$t] $m" | Out-File -FilePath $debugLog -Append -Encoding utf8
}

# 环境诊断（仅首次写入，避免刷屏）
if (-not (Test-Path (Join-Path $logDir 'env-logged.flag'))) {
    $ver = $PSVersionTable.PSVersion.ToString()
    $lang = $ExecutionContext.SessionState.LanguageMode
    "ENV psver=$ver langmode=$lang" | Out-File -FilePath $debugLog -Append -Encoding utf8
    New-Item -ItemType File -Force -Path (Join-Path $logDir 'env-logged.flag') | Out-Null
}

Log "=== called  Sound=[$Sound]  Volume=[$Volume]"

if (-not (Test-Path $Sound)) {
    Log "FILE_NOT_FOUND -> SystemSounds.Hand"
    [System.Media.SystemSounds]::Hand.Play()
    exit 1
}

# 加载 NAudio
$dll = Join-Path $PSScriptRoot 'NAudio.dll'
if (-not (Test-Path $dll)) {
    Log "NAUDIO_MISSING -> SystemSounds.Exclamation"
    [System.Media.SystemSounds]::Exclamation.Play()
    exit 1
}

try {
    Add-Type -Path $dll -ErrorAction Stop
    Log "NAudio loaded"
}
catch {
    # 同会话已加载过时 Add-Type 可能抛错，忽略继续用即可
    Log "NAudio Add-Type note: $($_.Exception.Message)"
}

$vol = [math]::Max(0.0, [math]::Min(1.0, $Volume))

try {
    $reader = New-Object NAudio.Wave.AudioFileReader($Sound)
    $reader.Volume = [single]$vol

    $waveOut = New-Object NAudio.Wave.WaveOutEvent
    $waveOut.Init($reader)
    $waveOut.Play()

    # 阻塞直到播完（WaveOutEvent 是异步播放；老版本 SoundPlayer.PlaySync 是同步的，这里手动等）
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($waveOut.PlaybackState -eq [NAudio.Wave.PlaybackState]::Playing) {
        Start-Sleep -Milliseconds 40
        if ($sw.Elapsed.TotalSeconds -gt 300) { break }  # 兜底：最多等 5 分钟，防死等
    }
    $waveOut.Dispose()
    $reader.Dispose()

    Log "PLAY OK (NAudio) waited=$([math]::Round($sw.Elapsed.TotalMilliseconds))ms"
}
catch {
    Log "PLAY FAILED: $($_.Exception.Message)"
    [System.Media.SystemSounds]::Exclamation.Play()
    exit 1
}

exit 0
