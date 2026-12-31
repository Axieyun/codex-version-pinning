# 操作细节与踩坑记录（2026-12-25 实机）

## 时间线

| 时间 | 事件 |
|---|---|
| 06:47 | 尝试安装 `26.1215.4371.0` MSIX，报 `0x80073D28`（需要管理员权限才能安装打包服务） |
| 06:49 | 用提权脚本 `install_old.ps1` 安装成功，`Get-AppxPackage` 显示 `26.1215.4371.0` |
| 07:08 起 | 启动后界面显示「版本：26.1221.11919」；排查发现那是 **Primary Runtime** 版本，不是应用版本 |
| 07:42–07:43 | Store 触发 `OnDemandRegisterOperation` + `updateList: 26.1215.4371.0 -> 26.1218.6710.0`，应用被重新注册成新版本 |
| 08:54 | 把运行时目录换成旧 bundle `26.1216.11921`（备份了 `26.1221.11919`） |
| 08:55 | hosts 屏蔽 + Store 策略 + 卸载 26.1218 再装回 26.1215（提权脚本 `downgrade2.ps1`） |
| 08:56 | 启动应用，日志显示运行时更新失败 `ERR_NAME_NOT_RESOLVED`，旧运行时保住 |
| 09:02 | Store 又 stage 了 `26.1218.6710.0` |
| 09:12 | 设置 `CODEX_SPARKLE_ENABLED=false` 并重启，日志 `enableUpdater=false`，更新探测清零 |

## 踩坑

1. **降级后界面还是新版本号**：查明是 Primary Runtime（`~\.cache\codex-runtimes\codex-primary-runtime\runtime.json` 的 `bundleVersion`）和插件 cache 的版本，不是应用版本。应用「关于」对话框显示的才是应用自身版本（内部号如 `26.1215.40051`）。
2. **`Get-AppxPackage` 的 Version 是 MSIX 4 段版本**（`26.1215.4371.0`），内部 Electron 版本在 `app.asar` 的 `package.json`（`26.1215.40051`）里。两个都会出现在日志/界面，别混。
3. **非管理员 `Add-AppxPackage` 失败**：`0x80073D28`。用 `Start-Process powershell -Verb RunAs` 跑提权脚本。
4. **系统代理绕过 hosts**：代理设置为 `127.0.0.1:30808` 时，`persistent.oaistatic.com` 走代理，hosts 的 `0.0.0.0` 不生效；必须加进 `ProxyOverride` 绕过列表。验证方式：`curl --noproxy '*'` 或看解析是否为 `0.0.0.0`。
5. **运行时更新触发条件**：旧版应用启动会检查 `runtime.json` 的版本 vs `LATEST.json` 的 `bundleVersion`。
   当时换入的旧运行时目录「mtime 与内容对不上」也会导致它判定为 missing 并重新下载（日志 `trigger=startup_missing`）。
   屏蔽 CDN 后，该请求以 `ERR_NAME_NOT_RESOLVED` 失败，旧运行时得以保留（日志 `primary_runtime_update_poll_failed`）。
6. **`CODEX_SPARKLE_ENABLED=false` 是全局开关**：应用启动时读 `process.env`，所以要用户环境变量 + 重启。
   设置后日志 `Launching app ... enableSparkle=false enableUpdater=false`。
7. **Store 重新 Stage**：即使设了 `AutoDownload=2`，当已注册包版本较低时 Store 依然会 Stage 更高版本（并且安装前若应用在跑会失败 `0x80073D02`）。要长期固定需要持续观察，或每次启动前清掉 staged 包。

## 2026-12-31：装回 26.1209 —— 与上面操作的关键差异

- 镜像仓 release `codex-app-26.1209.41427` 里有 `OpenAI.Codex_26.1209.5187.0_x64__2p2nqsd0c76g0.Msix`。
- 通过系统代理（`127.0.0.1:30808` velocore）向 github.com 发 TLS 会失败（`schannel: failed to receive handshake`），
  走直连可行（`curl.exe -L --ssl-no-revoke -C - -o ...`，约 4 分钟下完 737.9 MB）。
- 提权安装脚本顺序：先 `Get-Process ChatGPT,codex | Stop-Process -Force`，
  再 `Remove-AppxPackage`（当前 26.1218），再 `Add-AppxPackage 26.1209 msix`。
  安装后 `Get-AppxPackage` 返回 `26.1209.5187.0`，`app.asar` 的 `"version"` 为 `26.1209.41427`，
  日志 `release=26.1209.41427`。
- 装完发现：**`AppData\Local\OpenAI\Codex\bin\<hash>\codex.exe` 仍是旧版 CLI**（当时 0.180.0-alpha.5.1），
  它不随应用包回退 —— 因为它是从安装包 resources 复制到 AppData 的独立副本，只有删掉/换掉才会更新。
- **运行时 `runtime.json.bundleVersion` 仍为 26.1221.11919**，且 app 的 `enableUpdater=false`
  使其不会自动“自愈”回旧版。若要整套 12-09，需要再按 §5 换 runtime bundle。

## 实测版本对应（来自镜像仓/日志）

| 应用 MSIX 版本 | 内部版本 | 发布时间（UTC） |
|---|---|---|
| `26.1215.4371.0` | `26.1215.40051` | 2026-12-18 |
| `26.1215.5372.0` | `26.1215.41732` | 2026-12-19 |
| `26.1215.8310.0` | `26.1215.61830` | 2026-12-21 |
| `26.1218.5643.0` | `26.1218.42203` | 2026-12-22 |
| `26.1218.6710.0` | `26.1218.51550` | 2026-12-23 |
| `26.1218.14179.0` | `26.1218.102019` | 2026-12-28 |

运行时版本（日志中出现过）：`26.1216.10124`、`26.1216.11921`、`26.1221.11919`。
