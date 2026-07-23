# watchdog.ps1
# 后台看门狗（守护进程）。每 10 秒检查一次心跳文件：
#   若 Claude 处于 busy 状态（已开始干活但尚未结束）且距上次活动超过阈值（默认 180 秒），
#   判定为"长时间无响应/任务卡住"，播放提示音，并按阈值周期性重复提醒，直到活动恢复。
#   若 2 小时内无任何活动（无会话），自动退出以释放资源。

$ErrorActionPreference = 'SilentlyContinue'
. "$PSScriptRoot/config.ps1"
$cfg = Get-AlertConfig

$stateDir = Join-Path $env:TEMP 'claude-code-alert'
$hb = Join-Path $stateDir 'heartbeat.json'
$lock = Join-Path $stateDir 'watchdog.lock'
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
Set-Content -Path $lock -Value $PID

if (-not $cfg.watchdog.enabled) { exit }

$threshold = [int]$cfg.watchdog.thresholdSeconds
$sound = if ($cfg.watchdog.sound) { $cfg.watchdog.sound } else { $cfg.sound }
$lastAlert = 0

while ($true) {
    # 每次循环重新读取配置：若已被禁用（例如 install.ps1 -Scope Disable）则自动退出，确保静音能即时生效
    $cfg = Get-AlertConfig
    if (-not $cfg.watchdog.enabled) { break }

    Set-Content -Path $lock -Value $PID   # 续命锁
    $now = [int][DateTimeOffset]::Now.ToUnixTimeSeconds()

    if (Test-Path $hb) {
        try { $hbObj = Get-Content $hb -Raw | ConvertFrom-Json } catch { $hbObj = $null }
        if ($hbObj) {
            $busy = [bool]$hbObj.busy
            $last = [int]$hbObj.last
            $idleSec = $now - $last

            if ($busy -and $idleSec -gt $threshold) {
                if (($now - $lastAlert) -gt $threshold) {
                    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
                        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
                        "$PSScriptRoot/play-sound.ps1",
                        '-Sound', "$sound",
                        '-Volume', $cfg.volume
                    )
                    $lastAlert = $now
                    $hbObj.lastAlert = $now
                    $hbObj | ConvertTo-Json | Set-Content -Path $hb
                }
            } else {
                $lastAlert = 0
            }

            # 长时间无任何活动（例如电脑休眠后无会话），自动退出
            if ($idleSec -gt 7200) { break }
        }
    }

    Start-Sleep -Seconds 10
}
