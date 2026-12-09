# 卸载 wgr:// 协议注册（不影响编辑器本体）
$ErrorActionPreference = 'Stop'
$key = 'HKCU:\Software\Classes\wgr'
if (Test-Path $key) {
	Remove-Item -Path $key -Recurse -Force
	Write-Host 'wgr:// 协议注册已删除。' -ForegroundColor Green
} else {
	Write-Host '未找到 wgr:// 注册，无需卸载。'
}
Read-Host '按回车退出'
