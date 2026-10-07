# WindTorrent Free / Pro 与本地发布

WindTorrent 从同一 Flutter 代码库构建两个可同时安装的 Google Play 应用：

| Edition | applicationId | 广告 | 许可 |
| --- | --- | --- | --- |
| Free | `com.hienao.windtorrent` | 原生 Google Mobile Ads + UMP | 无 |
| Pro | `com.hienao.windtorrent.pro` | 不包含广告 SDK | Google Play 应用许可 |

Free 和 Pro 均初始化各自注册的 Firebase Android 应用，并使用同一套受隐私护栏保护的
Firebase Analytics 业务埋点。仅广告、UMP、广告标识符权限和广告配置属于 Free；不得以
“Pro 无广告”为由关闭 Pro 的 Firebase Analytics。

Google Play“数据安全”声明应与实际 SDK 和调用保持一致：

- 两个版本均申报大致位置、诊断信息、应用互动、设备 ID 或其他 ID，以及用于备份和
  下载器功能的可选文件/文档数据。
- 当前生产代码不调用 `AnalyticsService.setUserId`，且未集成 Firebase Crashlytics，
  因此两个版本均不得申报用户 ID、崩溃日志或其他应用性能数据。
- Free 因 Mobile Ads SDK 对大致位置、诊断信息、应用互动和设备 ID 申报收集与分享，
  用途包含广告、分析及欺诈防范；Pro 对这些数据只申报收集和分析，不申报分享或广告用途。
- 两个版本均允许用户连接自定义 HTTP 下载器，因此“所有用户数据是否在传输过程中加密”
  保持为“否”；不能仅根据 Firebase 使用 TLS 将其改为“是”。
- Pro 的广告 ID 声明必须为“否”，并与 Manifest 及发布脚本的广告标识符审计保持一致。

Free 保留原包名与上传签名，继续承接现有用户升级。Pro 是独立付费应用。旧的
`remove_ads` 应用内商品、恢复购买和 Cloudflare 购买验单均已移除，不提供旧权益迁移。

## 本地配置

Release 构建读取以下环境变量：

```text
ANDROID_KEYSTORE_FILE
ANDROID_KEYSTORE_PASSWORD
ANDROID_KEY_ALIAS
ANDROID_KEY_PASSWORD
PLAY_SERVICE_ACCOUNT_FILE
WINDTORRENT_FREE_ADMOB_APP_ID
WINDTORRENT_FREE_ADMOB_OVERVIEW_AD_UNIT_ID
WINDTORRENT_PRO_LICENSE_PUBLIC_KEY
```

Fish shell 中可使用 `set -Ux` 持久化导出 Free 的 AdMob 配置：

```fish
set -Ux WINDTORRENT_FREE_ADMOB_APP_ID 'ca-app-pub-xxxxxxxxxxxxxxxx~xxxxxxxxxx'
set -Ux WINDTORRENT_FREE_ADMOB_OVERVIEW_AD_UNIT_ID 'ca-app-pub-xxxxxxxxxxxxxxxx/xxxxxxxxxx'
```

只构建某个 edition 时，仅要求该 edition 的广告或许可配置。发布时使用的服务账号必须
同时拥有两个 Play 应用的发布权限。凭据、keystore 和真实私钥不得提交到 Git。

## 命令

```bash
# Debug
flutter run --flavor free
flutter run --flavor pro

# 构建并上传两个版本到 Internal Testing
./scripts/release-play.sh 1.2.0 --edition all --track internal

# 只构建和审计 Pro，不上传
./scripts/release-play.sh 1.2.0 --edition pro --build-only

# 重试当前版本
./scripts/release-play.sh --reuse-version --edition all --track internal
```

## versionCode 规则

- Google Play 允许的最大 `versionCode` 是 `2100000000`。
- Free 和 Pro 共用 `pubspec.yaml` 中的版本代码。新版本应先核实两个应用在 Play 各轨道已经使用的
  最高值，再从两者的最大值连续增加 `1`；不要使用日期或时间戳生成版本代码。
- 正常发布由脚本默认执行 `+1`。显式 `--version-code` 如果跨过多个数字会失败，防止再次产生
  大跨度跳号。
- 仅当本地版本落后于已经核实的 Play 远端状态时，使用
  `--version-code CODE --allow-version-code-gap`，其中 `CODE` 必须等于远端最高值加 `1`。
- 已上传到 Play 的高版本代码不能降低、重置或复用。

## 多语言更新说明

每个版本的 Google Play 更新说明放在：

```text
docs/play-store/release-notes/<版本号>/
├── en-US.txt
├── zh-CN.txt
└── ja-JP.txt
```

脚本会校验三个文件均存在、非空且不超过 Google Play 的 500 字符限制，然后同步到
`android/app/src/main/play/release-notes/<语言>/<轨道>.txt`，随 Free 和 Pro AAB 一起上传。
也可以通过 `--release-notes-dir DIR` 指定其他更新说明目录。

脚本会在上传前清理 Flutter 和 Gradle 构建产物，禁用 Gradle 构建缓存并强制重跑 Release
构建任务，然后核对 AAB 中每个架构的 Dart 库与本轮构建产物一致。之后还会审计 Pro 的运行时
依赖、DEX 和合并 Manifest。Pro 中出现 Mobile Ads、UMP、Ads Identifier、AdMob metadata 或广告权限时
发布会立即失败。Analyze 和 Flutter 测试也会在构建前运行。

## 发布外部配置

1. 在 Play Console 创建 `com.hienao.windtorrent.pro` 付费应用。
2. 为 Pro 取得应用专属 Google Play Licensing RSA 公钥。
3. 停止销售旧 `remove_ads` 商品。
4. 删除已部署的 `windtorrent-purchase-verifier` Worker。
5. 在 MyPlayAppPages 的 Markdown 源文件中更新 Free/Pro 商店链接和隐私披露，然后构建发布。

GitHub Actions 不参与检查、构建或发布；所有发布动作都从本机执行。
