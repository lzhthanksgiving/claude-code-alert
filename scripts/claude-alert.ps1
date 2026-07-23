# claude-alert.ps1
# 钩子主入口：根据事件类型写入"心跳"状态、按需播放提示音。
# 由 hooks.json 以 `-Event <事件名>` 调用。
#
# 事件映射：
#   PreToolUse          -> 标记 busy=true（不发声，仅更新心跳，供看门狗判断"正在干活"）
#   PostToolUse         -> 标记 busy=false（不发声）
#   PostToolUseFailure  -> 播放"错误"提示音
#   PermissionRequest   -> 播放"需要确认(yes)"提示音
#   Stop                -> 播放"任务完成/等你输入"提示音
#   Notification        -> 读取 stdin 分类：idle_prompt / agent_needs_input 播放"空闲等待"提示音

param(
    [Parameter(Mandatory = $true)]
    [string]$Event
)

$ErrorActionPreference = 'SilentlyContinue'
. "$PSScriptRoot/config.ps1"
$cfg = Get-AlertConfig

$stateDir = Join-Path $env:TEMP 'claude-code-alert'
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
$hb = Join-Path $stateDir 'heartbeat.json'

# 读取已有心跳
$hbObj = $null
if (Test-Path $hb) {
    try { $hbObj = Get-Content $hb -Raw | ConvertFrom-Json } catch { $hbObj = $null }
}
if (-not $hbObj) {
    $hbObj = [PSCustomObject]@{ busy = $false; last = 0; lastAlert = 0 }
}

$now = [int][DateTimeOffset]::Now.ToUnixTimeSeconds()
$hbObj.last = $now

$category = $null   # 非空表示需要发声
switch ($Event) {
    'PreToolUse'         { $hbObj.busy = $true;  $category = $null }
    'PostToolUse'        { $hbObj.busy = $false; $category = $null }
    'PostToolUseFailure' { $hbObj.busy = $false; $category = 'error' }
    'StopFailure'        { $hbObj.busy = $false; $category = 'error' }
    'PermissionRequest'  { $hbObj.busy = $false; $category = 'permission' }
    'Stop'               { $hbObj.busy = $false; $category = 'complete' }
    'Notification' {
        $hbObj.busy = $false
        $nt = $null
        try {
            $raw = [Console]::In.ReadToEnd()
            if ($raw) {
                $j = $raw | ConvertFrom-Json
                $nt = $j.notification_type
                if (-not $nt) { $nt = $j.type }
            }
        } catch { }
        if ($nt -in @('idle_prompt', 'agent_needs_input')) {
            $category = 'idle'
        } else {
            $category = $null
        }
    }
}

# 写回心跳
$hbObj | ConvertTo-Json | Set-Content -Path $hb

# 需要发声时：解析事件专属音效 -> 检查开关 -> 2 秒去重 -> 分离进程播放
if ($category) {
    $enabled = $true
    $eventSound = $cfg.sound   # fallback to global
    $eventCfg = $null
    if ($cfg.events.PSObject.Properties[$Event]) {
        $eventCfg = $cfg.events.($Event)
        $enabled = $eventCfg.enabled
        if ($eventCfg.sound) { $eventSound = $eventCfg.sound }
    }
    if ($enabled) {
        $deb = Join-Path $stateDir "last_$($category).txt"
        $dup = $false
        if (Test-Path $deb) {
            $prev = [int](Get-Content $deb -ErrorAction SilentlyContinue)
            if (($now - $prev) -lt 2) { $dup = $true }
        }
        if (-not $dup) {
            Set-Content -Path $deb -Value $now
            Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
                "$PSScriptRoot/play-sound.ps1",
                '-Sound', "$eventSound",
                '-Volume', $cfg.volume
            )
        }
    }
}
