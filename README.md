# Codex Version Pinning (Windows)

> 把 Codex 桌面客户端 + Primary Runtime 固定（降级/回退）到指定版本，并关掉自动更新与更新横幅的一套操作记录与脚本。

本文档整理自一次真实操作（2026-12-25，Windows，Store 版 `OpenAI.Codex`）。
所有命令与脚本都已在实机上跑通。**注意**：具体版本号会随日期变化，脚本里的版本号是当时的快照，
请按 README 的「怎么换版本」修改。

## 背景：Codex 为什么「降级了还显示新版本」

Codex 桌面版其实有 **两套独立的版本**：

| 组件 | 例子 | 存在位置 |
|---|---|---|
| **应用本体**（MSIX 包） | `26.1215.4371.0`（内部 Electron 版 `26.1215.40051`） | `C:\Program Files\WindowsApps\OpenAI.Codex_<版本>_x64__2p2nqsd0c76g0` |
| **Primary Runtime**（运行时 + 5 个插件） | `26.1221.11919` | `C:\Users\<user>\.cache\codex-runtimes\codex-primary-runtime\runtime.json` |

- 应用本体走 **Microsoft Store / MSIX** 更新。
- Primary Runtime 不走 Store，应用启动时会从 CDN 拉 `LATEST.json` 并**自动升级**：
  `https://persistent.oaistatic.com/codex-primary-runtime/latest/win32-x64/LATEST.json`
  （安装目录名写在 `runtime.json` 的 `runtimeRootDirectoryName`，解压到 `~\.cache\codex-runtimes\codex-primary-runtime`）。
- 界面上的「版本：26.1221.11919」之类，显示的常常是 **运行时/插件 bundle 版本**，不是应用本体。
  应用「关于」对话框显示的才是 `app.getVersion()`（内部版本号，如 `26.1215.40051`）。

所以只降级 MSIX 是不够的：下次启动应用会自动把运行时又拉回最新版（这就是当时看到的「降级后还是新版本号」）。

## 本次操作记录（2026-12-25）

### 1. 应用本体：降级到 `26.1215.4371.0`

- 目标版本的 MSIX 从镜像仓 `https://github.com/Wangnov/codex-app-mirror/releases` 下载，
  格式为 `OpenAI.Codex_<4 段版本>_x64__2p2nqsd0c76g0.Msix`（约 815 MB）。
- 需要**管理员权限**：非管理员 `Add-AppxPackage` 会报 `0x80073D28`（需要管理员权限才能安装打包服务）。
  用 `Start-Process ... -Verb RunAs` 起一个提权 PowerShell 跑脚本即可。
- 安装方式二选一：
  - 直接 `Add-AppxPackage -Path <msix>`（若当前已装版本更高，先在「应用」里卸载或用 `Remove-AppxPackage`）。
  - 或者按 `downgrade2.ps1` 的顺序：先 `Remove-AppxPackage` 再 `Add-AppxPackage`。
- 验证：`Get-AppxPackage -Name 'OpenAI.Codex' | Select Version, PackageFullName`。
  - **注意** `Get-AppxPackage` 显示的是 MSIX 4 段版本（`26.1215.4371.0`），
    内部版本看 `app.asar` 的 `package.json`（`26.1215.40051`）。

### 2. 防回弹一：关掉 Store 自动更新

- 注册表策略：
  ```
  HKLM\SOFTWARE\Policies\Microsoft\WindowsStore  AutoDownload  REG_DWORD = 2
  ```
  （2 = 关闭「应用自动更新」。）
- 另外，若 WindowsApps 下已经 Stage 了更高版本（例如 `OpenAI.Codex_26.1218.6710.0...`），
  Store 会在下次启动时直接把它注册上去（实测 2026-12-25 7:43 发生过一次）。
  - 要彻底避免，需要在 staging/未注册时用管理员把它 `Remove-AppxPackage -Package ...`（或 DeStage）。
  - 这一步没有一劳永逸的开关，只能防 Store 下载并在启动前清掉已 stage 包。

### 3. 防回弹二：挡掉运行时 CDN 与更新检查

运行时自动更新的入口是 `persistent.oaistatic.com`（LATEST.json 和 archive 都在这个域）以及 `updates.oaistatic.com`。

- `hosts` 屏蔽：
  ```
  C:\Windows\System32\drivers\etc\hosts
  0.0.0.0 persistent.oaistatic.com
  0.0.0.0 updates.oaistatic.com
  ```
  （改 hosts 需要管理员；备份在 `hosts.bak`。）
- **系统代理会绕过 hosts**（当时系统代理是 `127.0.0.1:30808`，clash/velocore 之类）。
  所以还要把它们加进**代理绕过列表**，强制走 hosts 的直连解析：
  ```
  HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings  ProxyOverride
  ...;persistent.oaistatic.com;updates.oaistatic.com
  ```
  验证：对 `persistent.oaistatic.com` 解析应为 `0.0.0.0`，应用日志出现
  `net::ERR_NAME_NOT_RESOLVED`。

### 4. 防回弹三：彻底关掉应用内更新器（连「检查」都不做）

只屏蔽 CDN 时，应用还会不断尝试探测 Store 更新。应用里的更新器受一个环境变量控制：

```
CODEX_SPARKLE_ENABLED=false
```
（代码：`shouldIncludeUpdater(...) => g(e, t, "win32", r)`，其中 `g = "false" !== r.CODEX_SPARKLE_ENABLED && ...`。）

设置为**用户环境变量**后重启 Codex：

```powershell
[Environment]::SetEnvironmentVariable('CODEX_SPARKLE_ENABLED','false','User')
```

验证：新会话日志里 `Launching app ... enableSparkle=false enableUpdater=false`，
并且 `windows-offers` / `windows-updater` 的 eligibility 日志为 0 条。

副作用：应用菜单里的「检查更新…」也一并失效（对已屏蔽更新的场景无影响）。

### 5. 运行时：换成旧 bundle

- 运行时 bundle 也可以单独回退。当时需要的旧版本是 `26.1216.11921`
  （对应 12-17/18 的应用），从官方 CDN 下载：
  ```
  https://persistent.oaistatic.com/codex-primary-runtime/26.1216.11921/codex-primary-runtime-win32-x64-26.1216.11921.tar.gz
  ```
  （约 403 MB。）
- 解压、替换步骤（**先完全退出 Codex**）：
  1. 把旧的 `~\.cache\codex-runtimes\codex-primary-runtime` 改名为备份（如 `codex-primary-runtime.backups\26.1221...`）；
  2. 把 `tar.gz` 解压到 `~\.cache\codex-runtimes\`，使解压出的 `codex-primary-runtime/` 成为当前目录；
  3. 确认 `codex-primary-runtime\runtime.json` 的 `bundleVersion` 是目标值；
  4. 删掉 `~\.codex\plugins\cache\openai-primary-runtime\*\26.1221.*` 之类的旧版插件缓存目录
     （应用启动后会自动从新运行时重新填充，如 `26.1216.11921`）。
- 验证：`runtime.json` 的 `bundleVersion`、`plugins\openai-primary-runtime\plugins\*\**.codex-plugin\plugin.json` 的 `version`、
  以及 `~\.codex\plugins\cache\openai-primary-runtime\*` 下的目录名，都应是同一个版本。
- 注意：不同 `runtime.json` 里的 `nodeVersion/pythonVersion` 等字段随 bundle 变化，不要手改。

### 6. 文件清单 / 脚本

| 文件 | 说明 |
|---|---|
| `scripts/check-versions.ps1` | 列出当前应用、内部版本、运行时、插件、CLI、Store/Host 状态 |
| `scripts/downgrade-app.ps1` | 提权脚本模板：卸载当前版本并安装指定 MSIX |
| `scripts/block-updates.ps1` | 提权脚本模板：hosts 屏蔽 + Store 策略 + ProxyOverride 绕过 |
| `scripts/install-runtime.ps1` | 下载并替换 Primary Runtime 到指定 bundle 版本 |
| `docs/notes.md` | 操作细节与踩坑记录 |
| `docs/api.md` | 运行时下载地址/清单结构 |

### 7. 已知与限制

- 实测时版本快照（2026-12-25）：应用 `26.1215.4371.0`（内部 `26.1215.40051`），运行时 `26.1216.11921`。
- 后续（2026-12-26）Store 又把客户端拉回了 `26.1218.6710.0`（内部 `26.1218.51550`），
  说明 **只靠 hosts + 取消 Store 策略** 并不能完全阻止 Store 的重新下载/注册，需要按需复查。
- 脚本里的版本号仅作示例，换版本时按「README → 怎么换版本」修改。

### 8. 2026-12-31 追加：装回 `26.1209`（成功）

目标：`26.1209.41427` / MSIX `26.1209.5187.0` / Build `40556` / CLI `0.177.4`。

**结果（实测）**：

| 项目 | 值 |
|---|---|
| MSIX（Windows 安装包） | `26.1209.5187.0` |
| 客户端内部版本（日志 `release=`） | `26.1209.41427` |
| Build | `40556` |
| 下载的安装包 | `E:\ai_agent\tools\codex\OpenAI.Codex_26.1209.5187.0_x64__2p2nqsd0c76g0.Msix`（773,705,386 字节） |
| 安装日志 | `E:\ai_agent\tools\codex\install_1209.log` |
| 安装脚本 | `E:\ai_agent\tools\codex\install_1209.ps1`（提权 `Remove-AppxPackage` + `Add-AppxPackage`） |

**下载路径（注意）**：
- 镜像仓 `Wangnov/codex-app-mirror` 的 release `codex-app-26.1209.41427` 里有
  `OpenAI.Codex_26.1209.5187.0_x64__2p2nqsd0c76g0.Msix`（737.9 MB）。
- 本机系统代理（`127.0.0.1:30808` velocore）对 GitHub TLS 握手失败（schannel 35），
  **走直连** 才下得动（`--ssl-no-revoke`，约 4 分钟）。

**附加提醒（重要）**：

1. **CLI 不会随应用回退**：这次装完后 `AppData\Local\OpenAI\Codex\bin\*\codex.exe` 仍是
   `0.180.0-alpha.5.1`（12-26 随 26.1218 复制出来的）。要让 CLI 也是 `0.177.4`，
   需要从 26.1209 安装包里取 `app\resources\codex.exe` 并覆盖/替换 `AppData\Local\OpenAI\Codex\bin\` 下那份
   （版本号可以 `codex.exe --version` 验证）。
2. **运行时也不会随应用回退**：装完后 `runtime.json.bundleVersion` 仍是 `26.1221.11919`
   （12-21 之后的新版运行时）。它现在不自动升级是因为 hosts 挡住了 `persistent.oaistatic.com`；
   要“全套 12-09 时代”需按 §5 把运行时也换成对应旧 bundle。
3. **Store 仍可能再次推送**：`reg add HKLM\SOFTWARE\Policies\Microsoft\WindowsStore /v AutoDownload /t REG_DWORD /d 2`
   只关“自动下载”，12-26 那次证明 Store 仍会在有更高已注册/已 stage 版本时更新。
   每次启动前可先看 `Get-AppxPackage OpenAI.Codex` 和 `WindowsApps` 里有没有更高版本目录。
