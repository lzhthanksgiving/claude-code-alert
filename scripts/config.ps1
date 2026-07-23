# config.ps1
# Configuration loader for claude-code-alert. Dot-source this file and call Get-AlertConfig.
#
# Config source priority (first found wins):
#   1. $env:CLAUDE_ALERT_CONFIG     -> explicit JSON file path
#   2. Project config                -> $env:CLAUDE_PROJECT_ROOT/.claude-code-alert/config.json
#   3. User config                   -> ~/.claude-code-alert/config.json
#   4. Plugin root config.json       -> $env:CLAUDE_PLUGIN_ROOT/config.json (bundled default, lowest)
#
# NOTE: The plugin-root config.json is only a bundled fallback. It MUST stay at the
#       lowest priority, otherwise it would shadow the project/user configs. The GUI's
#       "Current Project only" mode writes to the project config, which only takes effect
#       if it ranks above the plugin root.
#
# Environment overrides:
#   $env:CLAUDE_ALERT_SOUND          -> overrides global fallback sound only (not per-event sounds)
#
# Event config supports three shapes (backward compatible):
#   Boolean:  "PermissionRequest": true  -> { enabled: true, sound: $null }
#   String:   "Stop": "path/to/s.wav"    -> { enabled: true, sound: "path/to/s.wav" }
#   Object:   "Stop": { "enabled": true, "sound": "path" } -> used directly
#
# Per-event sound resolution order:
#   1. Event-specific sound (non-null)
#   2. Global "sound" field
#   3. Built-in default WAV (sounds/<event>.wav)
#   4. Ultimate fallback: sounds/default_alert.wav

$ErrorActionPreference = 'SilentlyContinue'

function Get-AlertConfig {
    # Determine plugin root
    $root = $env:CLAUDE_PLUGIN_ROOT
    if (-not $root) { $root = Split-Path -Parent $PSScriptRoot }

    # Find project root (for project-level config)
    $projectRoot = $env:CLAUDE_PROJECT_ROOT
    if (-not $projectRoot) {
        try { $projectRoot = (Get-Location).Path } catch { $projectRoot = $null }
    }

    # Build config file candidates (priority order: explicit > project > user > plugin-root default)
    $candidates = @()
    if ($env:CLAUDE_ALERT_CONFIG) { $candidates += $env:CLAUDE_ALERT_CONFIG }
    if ($projectRoot) { $candidates += (Join-Path $projectRoot '.claude-code-alert/config.json') }
    $candidates += (Join-Path $env:USERPROFILE '.claude-code-alert/config.json')
    if ($root) { $candidates += (Join-Path $root 'config.json') }

    # Load first available config file
    $rawCfg = $null
    $cfgSource = "defaults"
    foreach ($c in $candidates) {
        if (Test-Path $c) {
            try {
                $rawCfg = Get-Content $c -Raw | ConvertFrom-Json
                $cfgSource = $c
                break
            }
            catch { $rawCfg = $null }
        }
    }

    # --- Build default config object ---
    $defaultGlobalSound = Join-Path $root 'sounds/default_alert.wav'
    $defPermission    = Join-Path $root 'sounds/permission.wav'
    $defComplete      = Join-Path $root 'sounds/complete.wav'
    $defError         = Join-Path $root 'sounds/error.wav'
    $defIdle          = Join-Path $root 'sounds/idle.wav'
    $defStuck         = Join-Path $root 'sounds/stuck.wav'

    $out = [PSCustomObject]@{
        _source   = $cfgSource
        sound     = $defaultGlobalSound
        volume    = 1.0
        events    = [PSCustomObject]@{
            PermissionRequest   = [PSCustomObject]@{ enabled = $true; sound = $defPermission }
            Stop                = [PSCustomObject]@{ enabled = $true; sound = $defComplete }
            StopFailure         = [PSCustomObject]@{ enabled = $true; sound = $defError }
            PostToolUseFailure  = [PSCustomObject]@{ enabled = $true; sound = $defError }
            Notification        = [PSCustomObject]@{ enabled = $true; sound = $defIdle }
            PreToolUse          = [PSCustomObject]@{ enabled = $true; sound = $null }
            PostToolUse         = [PSCustomObject]@{ enabled = $true; sound = $null }
        }
        watchdog  = [PSCustomObject]@{
            enabled          = $true
            thresholdSeconds = 180
            sound            = $defStuck
        }
    }

    # --- Top-level disable flag ---
    $globalDisabled = $false
    if ($rawCfg -and $rawCfg.PSObject.Properties['enabled'] -and (-not $rawCfg.enabled)) {
        $globalDisabled = $true
    }

    # --- Merge loaded config over defaults ---
    if ($rawCfg) {
        if ($rawCfg.PSObject.Properties['sound'] -and $rawCfg.sound) {
            $out.sound = $rawCfg.sound
        }
        if ($rawCfg.PSObject.Properties['volume']) {
            $out.volume = [double]$rawCfg.volume
        }

        # Merge events
        if ($rawCfg.PSObject.Properties['events']) {
            foreach ($prop in $rawCfg.events.PSObject.Properties) {
                $eventName = $prop.Name
                $eventVal  = $prop.Value

                # Ensure the event key exists on output (auto-add unknown events)
                if (-not $out.events.PSObject.Properties[$eventName]) {
                    $out.events | Add-Member -NotePropertyName $eventName -NotePropertyValue ([PSCustomObject]@{ enabled = $true; sound = $null })
                }

                # Convert to normalized form
                $normalized = ConvertTo-EventConfig $eventVal
                $out.events.$eventName.enabled = $normalized.enabled
                if ($normalized.sound) {
                    $out.events.$eventName.sound = Resolve-SoundPath $normalized.sound $root
                }
            }
        }

        # Merge watchdog
        if ($rawCfg.PSObject.Properties['watchdog']) {
            $wd = $rawCfg.watchdog
            if ($wd.PSObject.Properties['enabled']) { $out.watchdog.enabled = [bool]$wd.enabled }
            if ($wd.PSObject.Properties['thresholdSeconds']) { $out.watchdog.thresholdSeconds = [int]$wd.thresholdSeconds }
            if ($wd.PSObject.Properties['sound'] -and $wd.sound) {
                $out.watchdog.sound = Resolve-SoundPath $wd.sound $root
            }
        }
    }

    # --- Environment variable overrides ---
    if ($env:CLAUDE_ALERT_SOUND -and (Test-Path $env:CLAUDE_ALERT_SOUND)) {
        $out.sound = $env:CLAUDE_ALERT_SOUND
    }

    # --- Global disable: mute everything ---
    if ($globalDisabled) {
        foreach ($p in $out.events.PSObject.Properties) {
            $out.events.($p.Name).enabled = $false
        }
        $out.watchdog.enabled = $false
    }

    # --- Validate all sound paths: fall back to default_alert.wav if missing ---
    if (-not (Test-Path $out.sound)) { $out.sound = $defaultGlobalSound }
    foreach ($p in $out.events.PSObject.Properties) {
        $snd = $out.events.($p.Name).sound
        if ($snd -and (-not (Test-Path $snd))) {
            $out.events.($p.Name).sound = $defaultGlobalSound
        }
    }
    if ($out.watchdog.sound -and (-not (Test-Path $out.watchdog.sound))) {
        $out.watchdog.sound = $defaultGlobalSound
    }

    return $out
}

# Helper: convert bool/string/object to normalized { enabled, sound }
function ConvertTo-EventConfig($value) {
    if ($null -eq $value) {
        return [PSCustomObject]@{ enabled = $true; sound = $null }
    }
    if ($value -is [bool]) {
        return [PSCustomObject]@{ enabled = $value; sound = $null }
    }
    if ($value -is [string]) {
        return [PSCustomObject]@{ enabled = $true; sound = $value }
    }
    # Object
    $enabled = $true
    $sound = $null
    if ($value.PSObject.Properties['enabled']) { $enabled = [bool]$value.enabled }
    if ($value.PSObject.Properties['sound'] -and $value.sound) { $sound = $value.sound }
    return [PSCustomObject]@{ enabled = $enabled; sound = $sound }
}

# Helper: resolve sound path (relative to plugin root, or absolute)
function Resolve-SoundPath($rawPath, $pluginRoot) {
    if (-not $rawPath) { return $null }
    if ([System.IO.Path]::IsPathRooted($rawPath)) { return $rawPath }
    return Join-Path $pluginRoot $rawPath
}
