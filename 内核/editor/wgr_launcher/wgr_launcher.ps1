# wgr:// 协议处理器 —— 由 install.ps1 注册，浏览器/编辑器通过 wgr://run?pack=<路径> 调起
# 职责：把地图包路径写进 文档/Word Game Redo/run_level.json（debug=true），再拉起游戏
param([string]$Url)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms | Out-Null

function Fail($msg) {
	[System.Windows.Forms.MessageBox]::Show($msg, 'wgr 启动器', 'OK', 'Error') | Out-Null
	exit 1
}

# ---- 解析 wgr://run?pack=... ----
$pack = ''
if ($Url) {
	if ($Url -match '^wgr://run\?(.*)$') {
		foreach ($kv in $Matches[1] -split '&') {
			$p = $kv -split '=', 2
			if ($p.Count -eq 2 -and $p[0] -eq 'pack') {
				$pack = [uri]::UnescapeDataString($p[1])
			}
		}
	}
}

# ---- 写 run_level.json（有 pack 才覆盖；没有就沿用现有文件，只负责拉起游戏）----
if ($pack) {
	if (-not (Test-Path -LiteralPath $pack)) {
		Fail "地图包路径不存在：`n$pack"
	}
	$docDir = Join-Path $env:USERPROFILE 'Documents\Word Game Redo'
	if (-not (Test-Path -LiteralPath $docDir)) {
		New-Item -ItemType Directory -Path $docDir -Force | Out-Null
	}
	$runLevel = @{
		path  = $pack.Replace('\', '/')
		debug = $true
	} | ConvertTo-Json
	$runLevelPath = Join-Path $docDir 'run_level.json'
	[IO.File]::WriteAllText($runLevelPath, $runLevel + "`n", (New-Object System.Text.UTF8Encoding($false)))
}

# ---- 读 config.json 拉起游戏 ----
$cfgPath = Join-Path $PSScriptRoot 'config.json'
if (-not (Test-Path -LiteralPath $cfgPath)) {
	Fail "缺少 config.json：`n$cfgPath`n`n请在编辑器'复制 config.json 内容'后粘贴到这里，或手动填 game_exe / project_path。"
}
try {
	$cfg = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
	Fail "config.json 解析失败：`n$_"
}
$exe  = [string]$cfg.game_exe
$proj = [string]$cfg.project_path
if (-not $exe -or -not (Test-Path -LiteralPath $exe)) {
	Fail "config.json 的 game_exe 无效：`n$exe`n`n请填 Godot 引擎（或导出成品）exe 的完整路径。"
}
if (-not $proj -or -not (Test-Path -LiteralPath $proj)) {
	Fail "config.json 的 project_path 无效：`n$proj`n`n请填 Godot 项目根目录（文字游戏 重做版）。"
}

Start-Process -FilePath $exe -ArgumentList @('--path', $proj)
exit 0
