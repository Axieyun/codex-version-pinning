# 运行时（Primary Runtime）下载与目录结构

## 最新清单（LATEST.json）

```
https://persistent.oaistatic.com/codex-primary-runtime/latest/win32-x64/LATEST.json
```

返回结构（示例）：

```json
{
  "archiveName": "codex-primary-runtime-win32-x64-26.1221.11919.tar.gz",
  "archiveSha256": "6e11eaa13c3906ca6cf135a5353f7be5d7f8a37f0133c0537251b49f21016bff",
  "archiveSizeBytes": 420812130,
  "archiveUrl": "https://persistent.oaistatic.com/codex-primary-runtime/26.1221.11919/codex-primary-runtime-win32-x64-26.1221.11919.tar.gz",
  "bundleFormatVersion": 2,
  "bundleVersion": "26.1221.11919",
  "format": "tar.gz",
  "nodeVersion": "24.24.0-cua.1",
  "pythonVersion": "3.12.16",
  "runtimeRootDirectoryName": "codex-primary-runtime",
  "targetArch": "x64",
  "targetPlatform": "win32"
}
```

- 旧版本 archive 仍可按同样路径直接下载：
  `https://persistent.oaistatic.com/codex-primary-runtime/<bundleVersion>/codex-primary-runtime-win32-x64-<bundleVersion>.tar.gz`
  （例如 `26.1216.11921` 有 423015259 字节）。
- 支持 Range 请求（`Accept-Ranges: bytes`，返回 206），大文件可并行分块下。
- 下载的压缩包解压后顶层目录就是 `codex-primary-runtime/`，包含 `dependencies/`、`plugins/`、`runtime.json`。

## 应用内使用的目录

| 路径 | 说明 |
|---|---|
| `~\.cache\codex-runtimes\codex-primary-runtime\` | 当前运行时 |
| `~\.cache\codex-runtimes\codex-primary-runtime\plugin\openai-primary-runtime\plugins\<name>\.codex-plugin\plugin.json` | 插件版本 |
| `~\.codex\plugins\cache\openai-primary-runtime\<name>\<version>\` | 应用加载的插件缓存副本 |

## 应用日志关键字

```
C:\Users\<user>\AppData\Local\Codex\Logs\YYYY\MM\DD\codex-desktop-*.log
```

- `[primary-runtime-installer] Primary runtime download source bundleVersion=... latestManifestUrl=...`
- `[primary-runtime-installer] primary_runtime_bundle_install_outcome ... errorCode=ERR_NAME_NOT_RESOLVED`
- `[install-primary-runtime] primary_runtime_dependencies_diagnose_finished bundleVersion=... installed=true`
- `Launching app ... enableSparkle=false enableUpdater=false`（关更新器后）

## 更新器代码位置（app.asar 内）

- Windows 更新器类：`windows-updater` / `windows-offers`
- `initializeWindowsUpdater()`：读取 `manifestUrl` / `storeReleaseFeedUrl` / `getStorePackageUrl`，
  并设置 `allowed: () => "allowed" === inAppUpdatesLaunchPolicy && false !== latestInAppUpdatesEnabled`
- `shouldIncludeUpdater`：`g = "false" !== process.env.CODEX_SPARKLE_ENABLED && ...`
- 运行时更新轮询：`startUpdatePolling()`，间隔默认用 `SPARKLE_UPDATE_INTERVAL_MINUTES`（分钟，未设为 900000 ms）
