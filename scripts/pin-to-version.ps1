# 一键固定 Codex 到指定版本（Windows）
# 用法（管理员）:
#   powershell -ExecutionPolicy Bypass -File pin-to-version.ps1 `
#       -MsixPath "E:\ai_agent\tools\codex\OpenAI.Codex_26.1209.5187.0_x64__2p2nqsd0c76g0.Msix" `
#       -RuntimeVersion 26.1216.11921 `
#       -BlockUpdates -DisableInAppUpdater
#
# 步骤: 停进程 -> 卸当前 -> 装 MSIX -> (可选) 换运行时 -> (可选) hosts/Store 屏蔽 -> (可选) 关应用内更新器
param(
    [Parameter(Mandatory = $true)][string]$MsixPath,
    [string]$RuntimeVersion = '',
    [switch]$BlockUpdates,
    [switch]$DisableInAppUpdater,
    [string]$LogPath = "$PSScriptRoot\..\pin-to-version.log"
)

$ErrorActionPreference = 'Stop'

# --- 自提权 ---
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-MsixPath', "`"$MsixPath`"", '-LogPath', "`"$LogPath`"")
    if ($RuntimeVersion) { $a += @('-RuntimeVersion', $RuntimeVersion) }
    if ($BlockUpdates) { $a += '-BlockUpdates' }
    if ($DisableInAppUpdater) { $a += '-DisableInAppUpdater' }
    Start-Process powershell.exe -ArgumentList $a -Verb RunAs | Out-Null
    return
}

function Write-Log($s) {
    $line = "$(Get-Date -Format o)  $s"
    Write-Host $s
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
}

if (-not (Test-Path $MsixPath)) { Write-Log "MSIX 不存在: $MsixPath"; exit 1 }
Write-Log "目标 MSIX: $MsixPath"

# 1) 停止 Codex
Get-Process ChatGPT, codex -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
Write-Log '已停止 Codex 进程'

# 2) 卸载当前版本并安装目标
try {
    Get-AppxPackage -Name 'OpenAI.Codex' | ForEach-Object {
        Write-Log "卸载 $($_.PackageFullName)"
        Remove-AppxPackage -Package $_.PackageFullName -ErrorAction Stop
    }
    Add-AppxPackage -Path $MsixPath -ErrorAction Stop
} catch {
    Write-Log "ERROR: $($_.Exception.Message)"
    exit 1
}
Get-AppxPackage -Name 'OpenAI.Codex' | ForEach-Object {
    Write-Log "已安装: $($_.Version)  $($_.PackageFullName)  status=$($_.Status)"
}

# 3) 可选：换 Primary Runtime
if ($RuntimeVersion) {
    Write-Log "换运行时 -> $RuntimeVersion"
    & "$PSScriptRoot\install-runtime.ps1" -BundleVersion $RuntimeVersion
}

# 4) 可选：hosts + Store 策略 + ProxyOverride
if ($BlockUpdates) {
    Write-Log '应用 block-updates.ps1'
    & "$PSScriptRoot\block-updates.ps1"
}

# 5) 可选：关掉应用内更新器（用户环境变量）
if ($DisableInAppUpdater) {
    [Environment]::SetEnvironmentVariable('CODEX_SPARKLE_ENABLED','false','User')
    Write-Log 'CODEX_SPARKLE_ENABLED=false 已写入用户环境变量（需重启 Codex 生效）'
}

Write-Log '完成。启动 Codex 后可运行 check-versions.ps1 复核。'
