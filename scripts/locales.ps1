# locales.ps1 - Translations for gui.ps1

$script:LocaleData = @{
    "zh" = @{
        title           = "Claude Code Alert - 设置"
        volume          = "音量"
        eventSounds     = "场景声音"
        permission      = "权限确认"
        permissionTip   = "Claude 弹出权限确认/yes对话框"
        complete        = "任务完成"
        completeTip     = "Claude 完成任务，等待下一步指令"
        error           = "命令出错"
        errorTip        = "工具/命令执行失败"
        idle            = "空闲等待"
        idleTip         = "Claude 空闲超时，需要用户输入"
        stuck           = "卡住检测"
        stuckTip        = "长时间任务无进展，看门狗周期提醒"
        browse          = "浏览"
        test            = "试听"
        watchdog        = "看门狗"
        watchdogEnable  = "启用看门狗（任务卡住时周期提醒）"
        threshold       = "超时阈值:"
        scope           = "作用域"
        scopeGlobal     = "全局 - 所有 Claude Code 会话生效"
        scopeProject    = "仅当前项目"
        scopeDisable    = "禁用（静音所有提醒）"
        project         = "项目:"
        detect          = "检测"
        restoreDefaults = "恢复默认"
        cancel          = "取消"
        save            = "保存"
        alreadyOpen     = "Claude Code Alert 设置面板已打开。"
        soundNotFound   = "找不到音频文件:"
        missingProject  = "请输入或检测项目路径。"
        saved           = "已保存到:"
        saveHint        = "执行 /reload-plugins 使其生效。"
        defaultsRestored = "已恢复默认设置。点击保存以应用。"
        configSource    = "配置来源:"
        defaults        = "(默认值)"
        language        = "语言"
    }
    "en" = @{
        title           = "Claude Code Alert - Settings"
        volume          = "Volume"
        eventSounds     = "Event Sounds"
        permission      = "Permission"
        permissionTip   = "Permission request / confirm dialog"
        complete        = "Complete"
        completeTip     = "Task finished, waiting for next instruction"
        error           = "Error"
        errorTip        = "Tool / command execution failure"
        idle            = "Idle"
        idleTip         = "Idle prompt / agent needs input"
        stuck           = "Stuck"
        stuckTip        = "Long task with no progress, watchdog alert"
        browse          = "Browse"
        test            = "Test"
        watchdog        = "Watchdog"
        watchdogEnable  = "Enable Watchdog (alert when task appears stuck)"
        threshold       = "Threshold:"
        scope           = "Scope"
        scopeGlobal     = "Global - all Claude Code sessions"
        scopeProject    = "Current Project only"
        scopeDisable    = "Disable (mute everything)"
        project         = "Project:"
        detect          = "Detect"
        restoreDefaults = "Restore Defaults"
        cancel          = "Cancel"
        save            = "Save"
        alreadyOpen     = "Claude Code Alert settings is already open."
        soundNotFound   = "Sound file not found:"
        missingProject  = "Please enter or detect a project path."
        saved           = "Saved to:"
        saveHint        = "Run /reload-plugins to apply."
        defaultsRestored = "Defaults restored. Click Save to apply."
        configSource    = "Config:"
        defaults        = "(defaults)"
        language        = "Language"
    }
}

function Get-Locale {
    param([string]$Lang)
    if ($LocaleData.ContainsKey($Lang)) { return $LocaleData[$Lang] }
    return $LocaleData["en"]
}

function Get-SystemLanguage {
    try {
        $culture = [System.Globalization.CultureInfo]::CurrentUICulture
        if ($culture.Name -match '^zh') { return "zh" }
        return "en"
    } catch { return "en" }
}
