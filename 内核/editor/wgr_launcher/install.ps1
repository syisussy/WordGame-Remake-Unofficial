# wgr:// 协议一键安装（用户级注册表，HKCU，无需管理员权限）
# 只需运行一次；之后浏览器/编辑器里的 wgr://run?pack=... 会调起 wgr_launcher.ps1
$ErrorActionPreference = 'Stop'
$root     = $PSScriptRoot
$launcher = Join-Path $root 'wgr_launcher.ps1'
$key      = 'HKCU:\Software\Classes\wgr'

if (-not (Test-Path -LiteralPath $launcher)) {
	Write-Host "找不到 $launcher" -ForegroundColor Red
	Read-Host '按回车退出'
	exit 1
}

# ---- 注册协议 ----
New-Item -Path $key -Force | Out-Null
Set-ItemProperty -Path $key -Name '(default)' -Value 'URL:Word Game Redo Protocol'
New-ItemProperty -Path $key -Name 'URL Protocol' -PropertyType String -Value '' -Force | Out-Null
New-Item -Path "$key\shell\open\command" -Force | Out-Null
$cmd = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $launcher + '" "%1"'
Set-ItemProperty -Path "$key\shell\open\command" -Name '(default)' -Value $cmd
Write-Host "wgr:// 协议注册成功（HKCU）" -ForegroundColor Green
Write-Host "  处理器：$cmd"

# ---- config.json 模板（已存在则不动）----
$cfgPath = Join-Path $root 'config.json'
if (-not (Test-Path -LiteralPath $cfgPath)) {
	$projDefault = (Join-Path $env:USERPROFILE 'Documents\文字游戏 重做版').Replace('\', '/')
	$cfg = @{
		game_exe     = ''              # 在这里填 Godot 引擎 exe 的完整路径
		project_path = $projDefault    # Godot 项目根目录
	} | ConvertTo-Json
	[IO.File]::WriteAllText($cfgPath, $cfg + "`n", (New-Object System.Text.UTF8Encoding($false)))
	Write-Host "已生成 config.json 模板：$cfgPath" -ForegroundColor Yellow
	Write-Host "请把 game_exe 填成 Godot 引擎 exe 路径（编辑器'复制 config.json 内容'按钮可一键生成）。" -ForegroundColor Yellow
} else {
	Write-Host "config.json 已存在，保持不动：$cfgPath"
}

Read-Host '安装完成，按回车退出'
