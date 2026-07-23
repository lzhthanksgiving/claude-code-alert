# play-sound.ps1
# 简单可靠的播放器（已验证可用，砍掉了在这台机器上永远假死的 WMPlayer.OCX 及其 STA 兜底）。
#
# 播放策略：
#   .wav            -> System.Media.SoundPlayer（进程内、即时、可靠）
#   .mp3 等其它格式 -> 用随插件打包的 ffmpeg 转码成临时 wav 再 SoundPlayer 播放
#                     （这样音量滑块才会生效；SoundPlayer 自身不支持音量）
#
# 约定：由 claude-alert.ps1 / watchdog.ps1 / GUI 以
#   -Sound <路径> -Volume <0~1> 调用。
#
# 调用方（claude-alert.ps1 / gui.ps1）一律通过 -EncodedCommand 把整条命令以
# base64(UTF-16) 传给 powershell.exe，因此中文 / 空格 / 特殊字符路径都原样无损。
#
# 调试：每次调用都会往 $env:TEMP/claude-code-alert/play-debug.log 追加日志，
# 方便排查"为什么没出声"。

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

# 环境诊断（仅在首次写入时记录，避免刷屏）
if (-not (Test-Path (Join-Path $logDir 'env-logged.flag'))) {
    $ver = $PSVersionTable.PSVersion.ToString()
    $lang = $ExecutionContext.SessionState.LanguageMode
    "ENV psver=$ver langmode=$lang" | Out-File -FilePath $debugLog -Append -Encoding utf8
    New-Item -ItemType File -Force -Path (Join-Path $logDir 'env-logged.flag') | Out-Null
}

Log "=== called  Sound=[$Sound]  Volume=[$Volume]"

function Play-WavFile($wav) {
    Add-Type -AssemblyName System.Windows.Forms
    $sp = New-Object System.Media.SoundPlayer $wav
    $sp.PlaySync()
}

if (-not (Test-Path $Sound)) {
    Log "FILE_NOT_FOUND -> SystemSounds.Hand"
    [System.Media.SystemSounds]::Hand.Play()
    exit 1
}

# WAV：直接播放（即时、可靠；SoundPlayer 忽略音量，属可接受取舍）
if ($Sound -match '\.wav$') {
    try {
        Log "WAV branch -> Play-WavFile"
        Play-WavFile $Sound
        Log "WAV OK"
    }
    catch {
        Log "WAV FAILED: $($_.Exception.Message)"
        [System.Media.SystemSounds]::Exclamation.Play()
    }
    exit 0
}

# 非 WAV：用 ffmpeg 转码后播放（应用音量）
$ffmpeg = $null
$fp = Join-Path $PSScriptRoot 'ffmpeg.exe'
if (Test-Path $fp) { $ffmpeg = $fp }
else {
    $c = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
    if ($c) { $ffmpeg = $c.Source }
}
Log "FFMPEG=[$ffmpeg] found=$(Test-Path $ffmpeg)"

if ($ffmpeg -and (Test-Path $ffmpeg)) {
    $tmp = Join-Path $env:TEMP ('cc_alert_' + [guid]::NewGuid().ToString('N') + '.wav')
    $errFile = Join-Path $env:TEMP ('cc_err_' + [guid]::NewGuid().ToString('N') + '.txt')
    $vol = [math]::Max(0.0, [math]::Min(1.0, $Volume))

    # 用 [char]34（双引号字符）拼接，完全不依赖反引号转义，规避任何转义损坏。
    $q = [char]34
    $argStr = ('-hide_banner -loglevel error -y -i ' + $q + $Sound + $q +
               ' -af ' + $q + ('volume=' + $vol) + $q +
               ' -ar 44100 -ac 2 -f wav ' + $q + $tmp + $q)
    Log "DBG Sound=[$Sound] vol=[$vol] tmp=[$tmp]"
    Log "argStr=[$argStr]"

    try {
        $proc = Start-Process -FilePath $ffmpeg -ArgumentList $argStr -NoNewWindow -Wait -PassThru -RedirectStandardError $errFile
        $rc = $proc.ExitCode
        $err = ''
        if (Test-Path $errFile) { $err = (Get-Content $errFile -Raw -ErrorAction SilentlyContinue) }
        Log "ffmpeg rc=$rc tmpExists=$(Test-Path $tmp) err=[$err]"
        if ($rc -eq 0 -and (Test-Path $tmp) -and (Get-Item $tmp).Length -gt 44) {
            Play-WavFile $tmp
            Log "MP3->WAV OK"
        }
        else {
            throw "ffmpeg exit $rc : $err"
        }
    }
    catch {
        Log "MP3 FAILED: $($_.Exception.Message)"
        [System.Media.SystemSounds]::Exclamation.Play()
    }
    finally {
        if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
        if (Test-Path $errFile) { Remove-Item $errFile -Force -ErrorAction SilentlyContinue }
    }
    exit 0
}

# 没有 ffmpeg 且不是 wav：退化为系统提示音
Log "NO_FFMPEG -> SystemSounds.Exclamation"
[System.Media.SystemSounds]::Exclamation.Play()
exit 1
