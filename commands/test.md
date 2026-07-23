---
description: 测试 claude-code-alert 插件的提示音是否能正常播放
---

运行以下命令播放一次当前配置对应的提示音，用于确认插件工作正常、声音能从外放音箱出来：

```bash
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& (Join-Path $env:CLAUDE_PLUGIN_ROOT 'scripts/test.ps1')"
```

如果能听到提示音，说明插件已就绪。若想更换为你自己的音频文件，请设置环境变量 `CLAUDE_ALERT_SOUND` 指向你的 mp3/wav，或在插件目录/用户目录的 `config.json` 中配置 `sound` 字段。
