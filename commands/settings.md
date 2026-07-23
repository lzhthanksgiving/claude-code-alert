---
description: 打开 claude-code-alert 插件设置界面，配置各场景的提示音
---

打开 claude-code-alert 的设置界面 (GUI)，你可以在这里：

- 为每个场景（权限确认、任务完成、命令出错、空闲等待、卡住检测）选择独立的提示音
- 调节全局音量
- 开关各场景的声音提醒
- 配置看门狗（卡住检测）的阈值
- 管理插件作用范围（全局 / 当前项目 / 禁用）
- 一键恢复默认设置

执行以下命令打开设置窗口：

```bash
powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -Command "& '${CLAUDE_PLUGIN_ROOT}/scripts/gui.ps1'"
```

关闭设置窗口后，新配置会在下一次事件触发时自动生效。
