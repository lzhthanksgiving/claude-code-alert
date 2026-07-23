# install.ps1
# Scope management and desktop shortcut creation for claude-code-alert.
# Usage:
#   .\install.ps1 -Scope Global    (install globally + create desktop shortcut)
#   .\install.ps1 -Scope Project   (install to current project)
#   .\install.ps1 -Scope Disable   (disable all alerts)
#   .\install.ps1 -Shortcut        (only create/update desktop shortcut)

param(
    [ValidateSet("Global", "Project", "Disable")]
    [string]$Scope,
    [switch]$Shortcut
)

$ErrorActionPreference = 'Stop'

# Resolve plugin root
$pluginRoot = $env:CLAUDE_PLUGIN_ROOT
if (-not $pluginRoot) { $pluginRoot = Split-Path -Parent $PSScriptRoot }

# Resolve project root
$projectRoot = $env:CLAUDE_PROJECT_ROOT
if (-not $projectRoot) {
    try { $projectRoot = (Get-Location).Path } catch { $projectRoot = $null }
}

function New-DesktopShortcut {
    param([string]$PluginRoot)
    $desktop = [Environment]::GetFolderPath('Desktop')
    $shortcutPath = Join-Path $desktop 'Claude Code Alert Settings.vbs'
    $vbsContent = @"
' claude-code-alert-settings.vbs - Launches the settings GUI without a terminal window
CreateObject("WScript.Shell").Run "powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -File ""$PluginRoot\scripts\gui.ps1""", 0, False
"@
    Set-Content -Path $shortcutPath -Value $vbsContent -Encoding ASCII
    # Remove old .bat shortcut if it exists
    $oldBat = Join-Path $desktop 'Claude Code Alert Settings.bat'
    if (Test-Path $oldBat) { Remove-Item $oldBat -Force }
    Write-Host "Desktop shortcut created: $shortcutPath"
}

function Set-ScopeGlobal {
    $configDir = Join-Path $env:USERPROFILE '.claude-code-alert'
    if (-not (Test-Path $configDir)) {
        New-Item -ItemType Directory -Force -Path $configDir | Out-Null
    }
    $configPath = Join-Path $configDir 'config.json'

    # Don't overwrite existing config, only create if missing
    if (-not (Test-Path $configPath)) {
        $defaultCfg = @{
            volume  = 1.0
            events  = @{
                PermissionRequest   = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/permission.wav' }
                Stop                = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/complete.wav' }
                PostToolUseFailure  = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/error.wav' }
                Notification        = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/idle.wav' }
            }
            watchdog = @{
                enabled          = $true
                thresholdSeconds = 180
                sound            = Join-Path $pluginRoot 'sounds/stuck.wav'
            }
        }
        $defaultCfg | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
        Write-Host "Created default config: $configPath"
    } else {
        Write-Host "Config already exists: $configPath"
    }

    New-DesktopShortcut -PluginRoot $pluginRoot
    Write-Host "Scope set to: Global"
}

function Set-ScopeProject {
    if (-not $projectRoot) {
        Write-Error "Cannot detect project root. Please run from within a project directory."
        return
    }
    $configDir = Join-Path $projectRoot '.claude-code-alert'
    if (-not (Test-Path $configDir)) {
        New-Item -ItemType Directory -Force -Path $configDir | Out-Null
    }
    $configPath = Join-Path $configDir 'config.json'

    if (-not (Test-Path $configPath)) {
        $defaultCfg = @{
            volume  = 1.0
            events  = @{
                PermissionRequest   = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/permission.wav' }
                Stop                = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/complete.wav' }
                PostToolUseFailure  = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/error.wav' }
                Notification        = @{ enabled = $true; sound = Join-Path $pluginRoot 'sounds/idle.wav' }
            }
            watchdog = @{
                enabled          = $true
                thresholdSeconds = 180
                sound            = Join-Path $pluginRoot 'sounds/stuck.wav'
            }
        }
        $defaultCfg | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
        Write-Host "Created project config: $configPath"
    } else {
        Write-Host "Project config already exists: $configPath"
    }

    Write-Host "Scope set to: Project ($projectRoot)"
}

function Set-ScopeDisable {
    $configDir = Join-Path $env:USERPROFILE '.claude-code-alert'
    if (-not (Test-Path $configDir)) {
        New-Item -ItemType Directory -Force -Path $configDir | Out-Null
    }
    $configPath = Join-Path $configDir 'config.json'

    $disabledCfg = @{
        enabled = $false
        volume  = 1.0
        events  = @{
            PermissionRequest   = @{ enabled = $false; sound = $null }
            Stop                = @{ enabled = $false; sound = $null }
            PostToolUseFailure  = @{ enabled = $false; sound = $null }
            Notification        = @{ enabled = $false; sound = $null }
        }
        watchdog = @{
            enabled          = $false
            thresholdSeconds = 180
        }
    }
    $disabledCfg | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
    Write-Host "All alerts disabled. Config written to: $configPath"

    # 立即终止正在运行的看门狗后台进程，确保彻底静音
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'watchdog\.ps1' } | ForEach-Object {
        try { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch { }
    }
    Write-Host "Any running watchdog processes have been stopped."

    Write-Host "To re-enable, open the settings GUI or run: .\install.ps1 -Scope Global"
}

# Main
if ($Shortcut) {
    New-DesktopShortcut -PluginRoot $pluginRoot
    exit
}

switch ($Scope) {
    'Global'   { Set-ScopeGlobal }
    'Project'  { Set-ScopeProject }
    'Disable'  { Set-ScopeDisable }
    default    {
        Write-Host "Usage: install.ps1 -Scope Global|Project|Disable"
        Write-Host "       install.ps1 -Shortcut"
        Write-Host ""
        Write-Host "  Global   - Install globally (~/.claude-code-alert/) + desktop shortcut"
        Write-Host "  Project  - Install to current project (<project>/.claude-code-alert/)"
        Write-Host "  Disable  - Mute all alerts"
        Write-Host "  Shortcut - Only create/update desktop shortcut"
    }
}
