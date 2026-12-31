
# 怎么换版本（操作手册）

以示例参数开头，按需替换：

```powershell
$AppVersion   = '26.1215.4371.0'          # 目标 MSIX 版本
$MsixPath     = "E:\path\OpenAI.Codex_${AppVersion}_x64__2p2nqsd0c76g0.Msix"
$RuntimeVer   = '26.1216.11921'           # 目标运行时 bundle
```

## 0. 先看当前装了什么

```powershell
powershell -ExecutionPolicy Bypass -File scripts\check-versions.ps1
```

## 1. 降级应用（管理员）

```powershell
powershell -ExecutionPolicy Bypass -File scripts\downgrade-app.ps1 `
  -MsixPath $MsixPath
```

或手动（管理员 PowerShell）：

```powershell
Get-AppxPackage -Name 'OpenAI.Codex' | ForEach-Object {
  Remove-AppxPackage -Package $_.PackageFullName
}
Add-AppxPackage -Path $MsixPath
```

> 非管理员会报 `0x80073D28`。脚本内部是用 `Start-Process ... -Verb RunAs` 提权跑的。

## 2. 防回弹：hosts + Store 策略 + 代理绕过（管理员）

```powershell
powershell -ExecutionPolicy Bypass -File scripts\block-updates.ps1
```

脚本做的事：备份 hosts，加 `0.0.0.0 persistent.oaistatic.com` / `updates.oaistatic.com`；
设 `HKLM\SOFTWARE\Policies\Microsoft\WindowsStore\AutoDownload = 2`；
把两个域名追加进 `HKCU\...\Internet Settings\ProxyOverride`。

## 3. 关掉应用内更新器（用户环境变量）

```powershell
[Environment]::SetEnvironmentVariable('CODEX_SPARKLE_ENABLED','false','User')
```

然后**完全退出并重开 Codex**（环境变量要新进程才继承）。

## 4. 运行时换到旧 bundle（先退出 Codex）

```powershell
powershell -ExecutionPolicy Bypass -File scripts\install-runtime.ps1 `
  -BundleVersion $RuntimeVer
```

脚本会：下载 tar.gz → 校验 → 解压 → 备份旧目录 → 替换 → 校验 `runtime.json`。

## 5. 验证

```powershell
powershell -ExecutionPolicy Bypass -File scripts\check-versions.ps1
```

期望：应用版本 = 目标 MSIX 版本，`runtime.json.bundleVersion` = 目标运行时版本，
插件 `plugin.json.version` 与 `~\.codex\plugins\cache\openai-primary-runtime\*` 目录名一致。

## 回滚（恢复更新）

```powershell
# 1) 恢复环境变量
[Environment]::SetEnvironmentVariable('CODEX_SPARKLE_ENABLED',$null,'User')
# 2) 恢复 hosts / ProxyOverride / Store 策略（用备份）
Copy-Item hosts.bak C:\Windows\System32\drivers\etc\hosts -Force      # 管理员
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' -Name AutoDownload
Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyOverride
# 3) 运行时：把备份目录改回 codex-primary-runtime 即可
```
