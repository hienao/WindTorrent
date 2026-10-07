---
name: windtorrent-release
description: 准备、构建和发布 WindTorrent Free/Pro 到 Google Play，包含版本号、多语言更新说明、Pro 无广告审计及失败重试。用户要求发版、上传内部测试版、生成发布包或维护应用发布流程时使用；公共介绍页和隐私页面发布使用 windtorrent-app-pages。
---

# WindTorrent Google Play 发布

从本地发布可追溯的 Free/Pro 版本及对应的全部语言更新说明。根据用户请求执行：检查流程只报告检查结果；只构建止于产物与审计；发布请求继续完成指定轨道提交。已有发布授权无需重复询问。

## 项目入口与范围

从 WindTorrent 仓库根目录执行命令。先读取当前 `AGENTS.md`、[发布文档](../../../docs/EDITIONS_AND_RELEASE.md)、[发布脚本](../../../scripts/release-play.sh) 和 `android/app/build.gradle`；脚本行为或参数变化时以实际实现为准。

| 配置 | WindTorrent 约定 |
| --- | --- |
| 版本来源 | `pubspec.yaml` 的 `version: x.y.z+versionCode` |
| Free | `com.hienao.windtorrent`；保留现有上传签名；包含 Mobile Ads 与 UMP |
| Pro | `com.hienao.windtorrent.pro`；Google Play Licensing；不包含广告 SDK |
| 默认发布范围 | Free + Pro，`internal`，`completed` |
| 更新说明 | `docs/play-store/release-notes/<versionName>/{en-US,zh-CN,ja-JP}.txt` |
| 发布入口 | `./scripts/release-play.sh`；GitHub Actions 不参与检查、构建或发布 |

用户指定 edition、轨道、状态或版本时遵循其选择。没有指定版本的新发版，读取当前版本并合理递增补丁版本；重试沿用原版本。正式轨道需要用户已明确要求正式发布；“发新版本”默认内部测试。

## 1. 确认版本、改动与环境

1. 检查 `git status --short`、当前分支、差异和最近版本提交/标签，确认将打包的内容。保留用户改动；若混有无法确定是否应进入本次产物的改动，先说明具体文件和影响。
2. 检查是否已有发版进程或尚未结束的上传。中断恢复先续读原任务日志和状态，不启动并发发布。
3. 新发版使用 `x.y.z` 版本名，并让 versionCode 从 Free、Pro 在 Play 所有轨道已经使用的最高值连续加 1。Google Play 上限是 `2100000000`；不要用日期、时间戳或语义版本生成 versionCode，也不能降低或复用已上传的值。脚本默认把本地当前值加 1；本地状态不能证明它大于 Play 已使用值，发版前应核实远端。只有本地落后于已核实的远端最高值时，才同时使用 `--version-code CODE --allow-version-code-gap`，且 `CODE` 必须是两个应用远端最高值中的较大者加 1。
4. 确认 Flutter/Dart、JDK 21 或 Android Studio JBR、Android SDK 可用。Pro 审计需要 `ANDROID_HOME` 或 `ANDROID_SDK_ROOT` 以及 build-tools 中的 `dexdump`。
5. 按发布范围检查以下环境变量是否已配置、引用文件是否存在；只报告是否就绪，不输出密码、密钥或服务账号 JSON 内容。

| 范围 | 环境变量 |
| --- | --- |
| 所有 Release 构建 | `ANDROID_KEYSTORE_FILE`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD` |
| Free 构建 | `WINDTORRENT_FREE_ADMOB_APP_ID`、`WINDTORRENT_FREE_ADMOB_OVERVIEW_AD_UNIT_ID` |
| Pro 构建 | `WINDTORRENT_PRO_LICENSE_PUBLIC_KEY` |
| 上传 Play | `PLAY_SERVICE_ACCOUNT_FILE`，服务账号需有目标应用和轨道权限 |

## 2. 准备全部语言的更新说明

先根据本次实际改动写用户可理解的更新摘要，再提供内容等价的英语、简体中文和日语版本。不能只写中文、复用上一版说明或宣称未实现的功能。

在 `docs/play-store/release-notes/<versionName>/` 创建：

```text
en-US.txt
zh-CN.txt
ja-JP.txt
```

每个文件非空且包含换行在内不超过 500 个字符。脚本会校验并复制到
`android/app/src/main/play/release-notes/<locale>/<track>.txt`，供 Free、Pro 共用并随 AAB 上传。
自定义说明目录使用 `--release-notes-dir DIR`；相对目录按仓库根目录解析。

检查脚本的 `SUPPORTED_RELEASE_NOTE_LOCALES` 与应用当前语言支持；新增应用语言时同步扩展更新说明。不要因为 NFC Studio 支持德语而给 WindTorrent 虚构德语界面支持。

## 3. 核对 edition 与披露相关变化

依本次差异检查权限、广告/分析 SDK、数据存储与网络处理的实际变化。涉及隐私披露时，由执行者根据代码判断是否需要调整 Play Data Safety 或隐私政策；没有相关变化时直接继续，不能仅因某个服务文件变化就要求用户判断。

- Free 必须保留既有包名和签名。
- Pro 的依赖、DEX、Manifest 不得含 Mobile Ads、UMP、AdMob metadata 或广告标识符权限；必须保留正确包名和 `com.android.vending.CHECK_LICENSE`。
- Free、Pro 均保留受隐私护栏控制的 Firebase Analytics。Pro 必须关闭 Advertising ID 收集与广告个性化信号；不能把“无广告”误解为关闭全部分析。
- 需要修改公共介绍页、隐私政策或 app-ads.txt 时，按 [windtorrent-app-pages](../windtorrent-app-pages/SKILL.md) 操作集中维护的 MyPlayAppPages；不在本仓库重建静态站点。

当前脚本没有 NFC Studio 的 `--disclosures-reviewed`、`--update-priority`、`--confirm-production` 参数，也不会自动 commit、tag 或 push。不要传不存在的参数或声称代码已推送。用户要求提交/推送时再完成对应 Git 操作，并只纳入本次授权的改动。

脚本会拒绝超过 Google Play 上限的 versionCode，也会拒绝未显式确认的跨号。不要为了绕过保护而使用 `--allow-version-code-gap`；该参数仅用于已回读 Play 远端状态后的版本恢复。

## 4. 执行检查、构建与发布

执行前明确本次 `versionName+versionCode`、edition、track、status 和更新说明目录；恢复发布时从原命令、日志和用户指令还原这些值。脚本参数是 `--status completed|draft`；`--release-status` 属于底层 Gradle 任务，不能传给脚本。

先准备目标版本的说明文件，再按用户意图选命令；示例中的 `1.2.0` 替换为本次确定的版本。用户要求“当前版本”时使用 `--reuse-version`，不递增版本号。

```bash
# 新版本：双 edition 内部测试
./scripts/release-play.sh 1.2.0 --edition all --track internal --status completed

# 当前版本：仅构建和审计 Pro
./scripts/release-play.sh --reuse-version --edition pro --build-only

# 当前版本：已确认两版均待上传，且原目标是 internal/completed
./scripts/release-play.sh --reuse-version --edition all --track internal --status completed
```

`--build-only` 仍会同步说明并执行检查和构建；与新版本号一起使用时还会修改版本，不是只读预览。先构建后上传时使用 `--reuse-version`，避免再次递增 versionCode。

脚本依次运行 `flutter clean`、`flutter pub get`、`dart analyze`、`flutter test`、Gradle clean、指定 edition 的无缓存全量 Release APK/AAB 构建、AAB Dart 库一致性校验、Pro 依赖/DEX/Manifest 审计，最后逐个 edition 调用 Gradle Play Publisher 并提交 edit。重试和 `--build-only` 也必须经过同样的全量构建，不复用上一次的原生中间产物。

默认执行完整检查。仅当同一应用代码和依赖的 Analyze/测试已有本轮成功记录，且后续修改不影响这些结果，才可用 `--skip-checks` 恢复发布并说明复用依据；该参数不跳过构建和 Pro 审计。

保持每个 edition 单独调用发布任务，确保 `--track`、`--release-status`、`--release-name` 应用于正确任务；若需要调整发布实现，保留当前镜像 init script 和发布任务的 `--rerun` 行为。

## 5. 处理中断与部分成功

**CHECKPOINT — 重试参数核对：** 恢复中断的发布并调用 `--reuse-version` 前，对比当前 `pubspec.yaml` 与原发布的版本名及 versionCode。若不一致，停止重传并定位原版本的代码与产物；不覆盖当前版本、不把新代码冒充旧包。已明确的发布授权无需再确认。

重试只选仍待上传的 edition，并显式传回原 track、`--status`；原来指定了 `--release-notes-dir` 时一并保留。脚本默认值不能代替原发布上下文。例如已确认 Free 成功、Pro 尚未上传，原目标是 internal 草稿且使用自定义说明目录时：

```bash
# 将路径替换为原命令中已核实的目录；使用前先完成上面的版本核对
./scripts/release-play.sh --reuse-version --edition pro --track internal \
  --status draft --release-notes-dir /path/to/original-notes
```

| 情况 | 下一步 |
| --- | --- |
| Analyze、测试、构建或审计失败 | 修复本次范围内的问题并重跑受影响检查；上传前问题未解决则停止 |
| 原发布任务仍在运行 | 继续查看其输出，等到明确结果；不要重复启动上传 |
| Free 已成功、Pro 未成功 | 先确认 Pro 没有活动上传并查明远端状态；已提交则只验证，确认尚未上传才按上述参数恢复 Pro。已上传但未提交时不重传 bundle，按下一行核实 edit |
| 上传超时、中断或结果不确定 | 查原日志和 Play Console/API 的目标轨道、版本号及 edit 状态，判断是否已提交；无法核实时报告不确定状态，不盲目重传或自动改版本号 |
| 提示 versionCode 已使用 | 核实该版本是否已发布或仅已上传；已有 bundle 不重复上传，需要时在原授权轨道完成发布或补充说明 |
| 凭据缺失、账户/应用权限不符 | 报告缺失配置或权限并停止上传；不更换应用、签名或发布账户绕过问题 |

不要因为一次失败就重发已成功的 edition。相同原因再次失败且没有新证据或修复时停止重复尝试，报告具体失败阶段与已成功部分。

## 6. 验证与交付

分别确认每个 edition 的上传完成、目标轨道/versionCode/status 正确，以及 edit 提交成功。仅出现上传进度 100% 或本地构建成功不足以证明发布完成。

比较三种语言源文件与目标轨道文件，确认内容一致；可访问 Play Console/API 时，回读该 release 的 `releaseNotes`，逐项核对语言与文本。若只验证到本地输入和发布日志，应明确远端文案未独立回读，不将其表述为已逐项核实。

交付时报告版本名和 versionCode、Free/Pro 各自结果、轨道和状态、更新说明语言及验证程度、检查/审计结果和 Git 状态。`completed` 是 Play 轨道提交状态，测试用户是否已经收到更新需要另行验证。
