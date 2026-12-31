# 阻止 Codex 自动更新：hosts 屏蔽 + Store 策略 + 代理绕过列表
# 必须管理员运行（脚本会自提权）
# 用法: powershell -ExecutionPolicy Bypass -File block-updates.ps1
param(
    [string]$LogPath = "$PSScriptRoot\..\block-updates.log"
)

$ErrorActionPreference = 'Stop'

# --- 自提权 ---
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-LogPath', "`"$LogPath`"")
    Start-Process powershell.exe -ArgumentList $argsList -Verb RunAs | Out-Null
    return
}

function Write-Log($s) {
    $line = "$(Get-Date -Format o)  $s"
    Write-Host $s
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
}

$blockHosts = @('persistent.oaistatic.com', 'updates.oaistatic.com')
$hostsPath = 'C:\Windows\System32\drivers\etc\hosts'

# 1) hosts
$hostsTxt = Get-Content $hostsPath -Raw
$toAdd = @()
foreach ($h in $blockHosts) {
    if ($hostsTxt -notmatch [regex]::Escape($h)) { $toAdd += "0.0.0.0 $h" }
}
if ($toAdd.Count -gt 0) {
    Copy-Item $hostsPath "$PSScriptRoot\..\hosts.bak" -Force
    Add-Content -Path $hostsPath -Value ("`r`n# codex update block (codex-version-pinning)`r`n" + ($toAdd -join "`r`n")) -Encoding ASCII
    Write-Log "hosts 已追加: $($toAdd -join ', ')"
} else {
    Write-Log 'hosts 已存在，跳过'
}

# 2) Store 自动更新策略
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore'
if (-not (Test-Path $pol)) { New-Item $pol -Force | Out-Null }
Set-ItemProperty $pol -Name AutoDownload -Value 2 -Type DWord
Write-Log 'HKLM\SOFTWARE\Policies\Microsoft\WindowsStore\AutoDownload = 2'

# 3) 代理绕过列表：hosts 的屏蔽在系统代理下无效，必须让这两个域名走直连
$isPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$po = (Get-ItemProperty $isPath -Name ProxyOverride -ErrorAction SilentlyContinue).ProxyOverride
if ($null -eq $po) { $po = '<local>' }
if ($po -notmatch 'persistent\.oaistatic\.com') {
    $newPo = ($po.TrimEnd(';') + ';' + ($blockHosts -join ';'))
    Set-ItemProperty $isPath -Name ProxyOverride -Value $newPo
    Write-Log "ProxyOverride 已更新"
} else {
    Write-Log 'ProxyOverride 已包含，跳过'
}

Write-Log '完成。记得重启 Codex 并设置 CODEX_SPARKLE_ENABLED=false（见 README）。'
