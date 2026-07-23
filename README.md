# claude-code-alert

> 当 Claude Code 需要你介入时，用**声音**把你拉回终端。支持**每场景独立音效** + **图形化设置界面**。

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows-blue.svg)](https://www.microsoft.com/windows)

> ⚠️ **仅支持 Windows**。本插件依赖 PowerShell 5.1 与 WPF（均随 Windows 10/11 自带），音频播放通过随包分发的 `NAudio.dll` 进程内解码（WAV/MP3 通吃），无需单独安装任何第三方运行库。

## 什么时候会响

| 场景 | 触发条件 | 默认音效 |
|------|----------|----------|
| 🔔 权限确认 | Claude 弹出权限对话框、等你点 yes | 轻叮 `permission.wav` |
| ✅ 任务完成 | Claude 干完活停下来等你下一步 | 上行双音 `complete.wav` |
| ❌ 命令出错 | 执行的命令报错（exit code != 0） | 下行嗡鸣 `error.wav` |
| ⏳ 空闲等你 | Claude 空闲超时、subagent 等你输入 | 短促叮声 `idle.wav` |
| 🕐 卡住检测 | 干活中超过阈值没进展 → 周期提醒 | 三连急嘀 `stuck.wav` |

<!-- 建议补充截图：把图片放到 docs/ 并更新下面的链接 -->
<!-- ![设置面板](docs/screenshot-settings.png) -->

## 前置条件

- **Windows 10 / 11**
- **PowerShell 5.1+**（Windows 自带，无需安装）
- **.NET Framework 4.x**（WPF 所需，Windows 自带）
- **Claude Code** 已安装并可用

## 安装

> 把下面的 `YOUR_USERNAME` 换成你自己的 GitHub 用户名（发布后替换）。

### 方式一：插件安装（推荐，给 Claude Code 用户）

```powershell
# 直接通过 git 仓库安装插件
claude plugin install https://github.com/lzhthanksgiving/claude-code-alert
```

或者先克隆再手动添加：

```powershell
git clone https://github.com/lzhthanksgiving/claude-code-alert.git
# 在 Claude Code 会话中执行：
#   /plugin add <克隆下来的目录路径>
```

安装后在 Claude Code 里执行一次 `/reload-plugins` 即可生效。

### 方式二：下载 Release ZIP

1. 到 [Releases](../../releases) 页面下载最新 `claude-code-alert-vX.Y.Z.zip`；
2. 解压到任意目录（例如 `~/claude-plugins/claude-code-alert`）；
3. 在 Claude Code 中 `/plugin add <解压目录>`；
4. 创建默认配置与桌面快捷方式：

```powershell
# 在解压目录里运行
powershell -File scripts/install.ps1 -Scope Global
```

## 设置面板

### 桌面快捷方式

双击 `claude-code-alert-gui.bat`。或运行安装脚本自动创建桌面快捷方式（见上方安装步骤）。

### 斜杠命令

在 Claude Code 会话中输入：

```
/claude-code-alert:settings
```

### 能做什么

- 🎵 每个场景独立选择音频文件（.wav / .mp3），一键试听
- 🔊 全局音量调节
- 🔘 独立开关各场景的声音提醒
- 🕐 看门狗开关 + 超时阈值
- 🌐 作用域管理：全局 / 当前项目 / 禁用
- 🔄 一键恢复默认设置

## 更换提示音

打开设置面板（桌面快捷方式或 `/claude-code-alert:settings`），在 GUI 中为每个场景浏览选择音频文件，点 Test 试听，点 Save 保存。

也支持手动编辑配置文件（`~/.claude-code-alert/config.json`）：

```jsonc
{
  "volume": 1.0,
  "events": {
    "PermissionRequest":  { "enabled": true, "sound": "D:/my-sounds/permission.mp3" },
    "Stop":               { "enabled": true, "sound": null },   // null = 使用内置默认
    "PostToolUseFailure": { "enabled": true, "sound": null },
    "Notification":       { "enabled": false }                  // 关闭空闲提醒
  },
  "watchdog": {
    "enabled": true,
    "thresholdSeconds": 180,
    "sound": "D:/my-sounds/stuck.wav"
  }
}
```

> 向后兼容：旧版 `"Stop": true` 格式仍然有效，会自动使用内置默认音效。

## 禁用 / 卸载

- **临时静音**：GUI 中选「Disable」保存
- **CLI 禁用**：`claude plugin disable claude-code-alert`
- **彻底删除**：`claude plugin remove claude-code-alert`

## 构建与发布

### 本地打包

```powershell
.\build-release.ps1
```

会在仓库根目录生成 `claude-code-alert-vX.Y.Z.zip`（已排除个人 `config.json`、日志与 `.git`）。

### 自动 Release（GitHub Actions）

给仓库打 `v*` 标签并推送即可自动构建并发布：

```powershell
git tag v2.0.0
git push origin v2.0.0
```

CI（`.github/workflows/release.yml`）会自动打包并在 GitHub Releases 上传 ZIP。

## 文件结构

```
claude-code-alert/
├── .claude-plugin/plugin.json      # 插件清单
├── hooks/hooks.json                # 钩子注册（7 个事件）
├── scripts/
│   ├── config.ps1                  # 配置加载（向后兼容旧格式）
│   ├── claude-alert.ps1            # 钩子主逻辑（心跳 + 每事件音效分发）
│   ├── play-sound.ps1              # 音频播放（NAudio 进程内解码，支持 WAV/MP3）
│   ├── NAudio.dll                  # 音频解码库（net35，随包分发，play-sound.ps1 自动加载）
│   ├── generate-sounds.ps1         # PCM 音效合成器（5 个内置 WAV）
│   ├── gui.ps1                     # WPF 图形化设置界面
│   ├── install.ps1                 # 作用域管理 + 桌面快捷方式
│   ├── start-watchdog.ps1          # 守护进程启动
│   ├── watchdog.ps1                # 后台看门狗
│   └── test.ps1                    # 测试发声
├── commands/
│   ├── test.md                     # /claude-code-alert:test
│   └── settings.md                 # /claude-code-alert:settings
├── sounds/
│   ├── default_alert.wav           # 兜底默认音效
│   ├── permission.wav              # 权限确认音
│   ├── complete.wav                # 任务完成音
│   ├── error.wav                   # 命令出错音
│   ├── idle.wav                    # 空闲等待音
│   └── stuck.wav                  # 卡住提醒音
├── claude-code-alert-gui.bat       # 桌面快捷方式启动器
├── config.example.json
├── build-release.ps1               # 本地打包脚本
├── LICENSE
└── README.md
```

## 许可证

[MIT](LICENSE) © 2026 cc提示
