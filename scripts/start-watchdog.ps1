# start-watchdog.ps1
# 由 SessionStart 钩子调用。负责确保后台看门狗只启动一个实例（基于锁文件）。

$ErrorActionPreference = 'SilentlyContinue'
$stateDir = Join-Path $env:TEMP 'claude-code-alert'
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
$lock = Join-Path $stateDir 'watchdog.lock'

# 若看门狗已在配置中被禁用（例如 install.ps1 -Scope Disable），则直接不启动
. "$PSScriptRoot/config.ps1"
$cfg = Get-AlertConfig
if (-not $cfg.watchdog.enabled) { exit }

$running = $false
if (Test-Path $lock) {
    $pidOld = Get-Content $lock -ErrorAction SilentlyContinue
    if ($pidOld -and (Get-Process -Id $pidOld -ErrorAction SilentlyContinue)) {
        $running = $true
    }
}

if (-not $running) {
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
        "$PSScriptRoot/watchdog.ps1"
    )
}
