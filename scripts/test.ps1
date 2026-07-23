# test.ps1
# 测试 claude-code-alert 提示音。
#   无参数   -> 播放全局默认音效
#   -Event <事件名> -> 播放该事件对应的专属音效
#   可指定的事件名: PermissionRequest, Stop, PostToolUseFailure, Notification

param(
    [string]$Event
)

$ErrorActionPreference = 'SilentlyContinue'
. "$PSScriptRoot/config.ps1"
$cfg = Get-AlertConfig

# Resolve which sound to play
$soundToPlay = $cfg.sound
$label = "Global"

if ($Event) {
    $label = $Event
    if ($cfg.events.PSObject.Properties[$Event]) {
        $evt = $cfg.events.($Event)
        if ($evt.sound) { $soundToPlay = $evt.sound }
    }
}

Write-Host "Testing sound for [$label]"
Write-Host "  File: $soundToPlay"
Write-Host "  Exists: $(Test-Path $soundToPlay)"
Write-Host ""

& "$PSScriptRoot/play-sound.ps1" -Sound $soundToPlay -Volume $cfg.volume
