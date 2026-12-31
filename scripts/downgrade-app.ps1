# 降级/重装 Codex 应用本体到指定 MSIX
# 必须管理员运行（脚本会自提权）
# 用法:
#   powershell -ExecutionPolicy Bypass -File downgrade-app.ps1 -MsixPath E:\path\OpenAI.Codex_26.1215.4371.0_x64__2p2nqsd0c76g0.Msix
param(
    [Parameter(Mandatory = $true)][string]$MsixPath,
    [string]$LogPath = "$PSScriptRoot\..\downgrade-app.log"
)

$ErrorActionPreference = 'Stop'

# --- 自提权 ---
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-MsixPath', "`"$MsixPath`"", '-LogPath', "`"$LogPath`"")
    Start-Process powershell.exe -ArgumentList $argsList -Verb RunAs | Out-Null
    return
}

function Write-Log($s) {
    $line = "$(Get-Date -Format o)  $s"
    Write-Host $s
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
}

if (-not (Test-Path $MsixPath)) { Write-Log "MSIX 不存在: $MsixPath"; exit 1 }

Write-Log "开始降级; 目标 MSIX = $MsixPath"
Write-Log '--- 之前 ---'
Get-AppxPackage -Name 'OpenAI.Codex' | ForEach-Object { Write-Log "  $($_.Version)  $($_.PackageFullName)" }

try {
    Get-AppxPackage -Name 'OpenAI.Codex' | ForEach-Object {
        Write-Log "移除 $($_.Version)"
        Remove-AppxPackage -Package $_.PackageFullName -ErrorAction Stop
    }
    Write-Log '安装目标 MSIX...'
    Add-AppxPackage -Path $MsixPath -ErrorAction Stop
} catch {
    Write-Log "ERROR: $($_.Exception.Message)"
    exit 1
}

Write-Log '--- 之后 ---'
Get-AppxPackage -Name 'OpenAI.Codex' | ForEach-Object {
    Write-Log "  $($_.Version)  $($_.PackageFullName)  status=$($_.Status)"
}
Write-Log '完成'
