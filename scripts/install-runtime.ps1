# 把 Codex Primary Runtime 换成指定 bundle 版本（默认 26.1216.11921）
# 用法: powershell -ExecutionPolicy Bypass -File install-runtime.ps1 [-BundleVersion 26.1216.11921] [-Force]
param(
    [string]$BundleVersion = '26.1216.11921',
    [switch]$Force,
    [string]$BaseUrl = 'https://persistent.oaistatic.com/codex-primary-runtime'
)

$ErrorActionPreference = 'Stop'
$rtRoot = Join-Path $env:USERPROFILE '.cache\codex-runtimes'
$rtDir  = Join-Path $rtRoot 'codex-primary-runtime'
$backupRoot = Join-Path $rtRoot 'codex-primary-runtime.backups'

function Write-Log($s) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $s) }

# 0) 检查 Codex 是否还在跑
$procs = Get-Process ChatGPT, codex -ErrorAction SilentlyContinue
if ($procs -and -not $Force) {
    Write-Host 'Codex 正在运行，请先完全退出（或加 -Force 强制继续，但可能失败）。'
    exit 1
}

# 1) 下载 bundle
$url = "$BaseUrl/$BundleVersion/codex-primary-runtime-win32-x64-$BundleVersion.tar.gz"
$tar = Join-Path $env:TEMP "codex-primary-runtime-$BundleVersion.tar.gz"
if (-not (Test-Path $tar) -or (Get-Item $tar).Length -lt 1MB) {
    Write-Log "下载 $url"
    & curl.exe -L --fail --retry 5 -o $tar $url
    if ($LASTEXITCODE -ne 0) { Write-Host '下载失败'; exit 1 }
}
Write-Log ("bundle: {0} MB" -f [math]::Round((Get-Item $tar).Length / 1MB, 1))

# 2) 解压到临时目录
$stage = Join-Path $rtRoot ("stage-$BundleVersion-" + (Get-Random))
New-Item -ItemType Directory -Path $stage -Force | Out-Null
Write-Log "解压到 $stage"
& tar.exe -xzf $tar -C $stage
if ($LASTEXITCODE -ne 0) { Write-Host '解压失败'; exit 1 }
$newDir = Join-Path $stage 'codex-primary-runtime'
if (-not (Test-Path (Join-Path $newDir 'runtime.json'))) { Write-Host '解压结果缺 runtime.json'; exit 1 }

$gotVer = (Get-Content (Join-Path $newDir 'runtime.json') -Raw | ConvertFrom-Json).bundleVersion
Write-Log "解压出的版本: $gotVer"
if ($gotVer -ne $BundleVersion) { Write-Host '版本不匹配'; exit 1 }

# 3) 备份当前 runtime 并替换
if (Test-Path $rtDir) {
    if (-not (Test-Path $backupRoot)) { New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null }
    $curVer = 'unknown'
    try { $curVer = (Get-Content (Join-Path $rtDir 'runtime.json') -Raw | ConvertFrom-Json).bundleVersion } catch {}
    $bk = Join-Path $backupRoot ("$curVer-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Write-Log "备份当前 runtime ($curVer) -> $bk"
    Move-Item $rtDir $bk
}
Write-Log '替换 runtime 目录'
Move-Item $newDir $rtDir
Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue

# 4) 清理插件缓存里的旧版本目录（下次启动会按新运行时重建）
$cache = Join-Path $env:USERPROFILE '.codex\plugins\cache\openai-primary-runtime'
if (Test-Path $cache) {
    Get-ChildItem $cache -Directory | ForEach-Object {
        Get-ChildItem $_.FullName -Directory | Where-Object { $_.Name -ne $BundleVersion } | ForEach-Object {
            Remove-Item $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# 5) 校验
$finalVer = (Get-Content (Join-Path $rtDir 'runtime.json') -Raw | ConvertFrom-Json).bundleVersion
Write-Log "完成: runtime.json bundleVersion = $finalVer"
