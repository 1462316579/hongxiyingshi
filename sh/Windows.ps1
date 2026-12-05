# Windows 端 (Flutter Windows Desktop) 打包脚本
# 用法: .\sh\Windows.ps1 [-Target zip|exe|msix|all]
#
# 环境要求:
#   - Flutter SDK (stable, Windows desktop enabled)
#   - Visual Studio (Desktop development with C++)
#   - fastforge: dart pub global activate fastforge
#
# 混淆: 通过 fastforge 传递 --obfuscate 与 --split-debug-info。
#       符号文件输出到 build/symbols/windows/，请妥善保存用于崩溃还原。

param(
  [string]$Target = "zip",
  [string]$ApiBaseUrl = $env:API_BASE_URL
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$AppDir = Resolve-Path (Join-Path $ScriptDir "..")
Set-Location $AppDir

$SymbolDir = "build/symbols/windows"
New-Item -ItemType Directory -Force -Path $SymbolDir | Out-Null

if (-not (Get-Command fastforge -ErrorAction SilentlyContinue)) {
  Write-Host "==> 未找到 fastforge，尝试安装..."
  dart pub global activate fastforge
}

Write-Host "==> flutter pub get"
flutter pub get

switch ($Target) {
  "zip" { $Targets = "zip" }
  "exe" { $Targets = "exe" }
  "msix" { $Targets = "msix" }
  "all" { $Targets = "zip,exe" }
  default { throw "未知目标: $Target (支持: zip|exe|msix|all)" }
}

$extraArgs = @("--flutter-build-args", "obfuscate,split-debug-info=$SymbolDir")
if ($ApiBaseUrl) {
  $extraArgs += @("--build-dart-define", "API_BASE_URL=$ApiBaseUrl")
}

Write-Host "==> fastforge package --platform windows --targets $Targets"
fastforge package --platform windows --targets $Targets --no-version-check @extraArgs

Write-Host "==> 产物目录: dist/"
Write-Host "==> 符号目录: $SymbolDir (请妥善保存)"
