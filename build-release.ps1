# build-release.ps1
# 在本地打包一个可分发的插件 ZIP（排除个人 config.json、日志、.git）。
# 用法：在仓库根目录运行  .\build-release.ps1
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$stage = Join-Path $env:TEMP ('cca-build-' + (Get-Date -Format 'yyyyMMddHHmmss'))
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

# 排除项：个人配置、版本控制、CI、日志
$exclude = @('.git', '.github', 'config.json', '*.log')

Get-ChildItem -Path $repoRoot -Force | Where-Object { $_.Name -notin $exclude } | ForEach-Object {
    Copy-Item -Recurse -Force $_.FullName -Destination (Join-Path $stage $_.Name)
}

# 版本号取自 plugin.json
$version = 'v2.0.0'
try {
    $pj = Get-Content (Join-Path $repoRoot '.claude-plugin/plugin.json') -Raw | ConvertFrom-Json
    if ($pj.version) { $version = 'v' + $pj.version }
} catch { }

$zip = Join-Path $repoRoot ("claude-code-alert-$version.zip")
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force

Write-Host "Built distributable package: $zip"
Write-Host "Size: $([math]::Round((Get-Item $zip).Length / 1KB, 1)) KB"
