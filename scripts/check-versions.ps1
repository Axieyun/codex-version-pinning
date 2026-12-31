# 查看当前 Codex 版本状态
# 用法: powershell -ExecutionPolicy Bypass -File check-versions.ps1
$ErrorActionPreference = 'SilentlyContinue'

Write-Host '=== 应用本体 ==='
$pkg = Get-AppxPackage -Name 'OpenAI.Codex'
if ($pkg) {
    $pkg | Select-Object Name, Version, PackageFullName, Status | Format-List
    $asar = Join-Path $pkg.InstallLocation 'app\resources\app.asar'
    if (Test-Path $asar) {
        $bytes = [System.IO.File]::ReadAllBytes($asar)
        # app.asar 头部是 JSON；用简单方式找 "version":"26.x.x"
        $txt = [System.Text.Encoding]::ASCII.GetString($bytes, 0, [Math]::Min($bytes.Length, 4000000))
        $m = [regex]::Match($txt, '"version"\s*:\s*"(26\.\d+\.\d+)"')
        if ($m.Success) { Write-Host "internal version: $($m.Groups[1].Value)" }
    }
} else {
    Write-Host '未安装 OpenAI.Codex'
}

Write-Host '=== WindowsApps 目录 ==='
Get-ChildItem 'C:\Program Files\WindowsApps' -Directory -Filter 'OpenAI.Codex*' |
    Select-Object Name, LastWriteTime | Format-Table -AutoSize

Write-Host '=== Primary Runtime ==='
$rt = Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\runtime.json'
if (Test-Path $rt) {
    Get-Content $rt -Raw | ConvertFrom-Json |
        Select-Object bundleVersion, nodeVersion, pythonVersion | Format-List
} else { Write-Host '未找到 runtime.json' }

Write-Host '=== 运行时插件版本 ==='
$plugRoot = Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\plugins\openai-primary-runtime\plugins'
Get-ChildItem $plugRoot -Directory | ForEach-Object {
    $pj = Join-Path $_.FullName '.codex-plugin\plugin.json'
    if (Test-Path $pj) {
        $v = (Get-Content $pj -Raw | ConvertFrom-Json).version
        Write-Host ("{0,-16} {1}" -f $_.Name, $v)
    }
}

Write-Host '=== 插件缓存 (~/.codex/plugins/cache/openai-primary-runtime) ==='
$cache = Join-Path $env:USERPROFILE '.codex\plugins\cache\openai-primary-runtime'
Get-ChildItem $cache -Directory | ForEach-Object {
    $sub = Get-ChildItem $_.FullName -Directory | ForEach-Object { $_.Name }
    Write-Host ("{0,-16} {1}" -f $_.Name, ($sub -join ', '))
}

Write-Host '=== CLI ==='
$cli = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\bin'
if (Test-Path $cli) {
    Get-ChildItem $cli -Directory | ForEach-Object {
        $exe = Join-Path $_.FullName 'codex.exe'
        if (Test-Path $exe) {
            $ver = (& $exe --version 2>&1 | Select-Object -First 1)
            Write-Host ("{0,-20} {1}" -f $_.Name, $ver)
        }
    }
}

Write-Host '=== 防回弹状态 ==='
$envVar = [Environment]::GetEnvironmentVariable('CODEX_SPARKLE_ENABLED','User')
Write-Host "CODEX_SPARKLE_ENABLED (User) = $envVar"

$hosts = 'C:\Windows\System32\drivers\etc\hosts'
$lines = Select-String -Path $hosts -Pattern 'oaistatic' -ErrorAction SilentlyContinue
if ($lines) { $lines | ForEach-Object { Write-Host ("hosts: " + $_.Line.Trim()) } } else { Write-Host 'hosts: 无 oaistatic 屏蔽' }
$po = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue).ProxyOverride
Write-Host ("ProxyOverride: " + $po)
$ad = (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' -Name AutoDownload -ErrorAction SilentlyContinue).AutoDownload
Write-Host "Store AutoDownload policy: $ad"
