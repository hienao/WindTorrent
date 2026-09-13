# WindTorrent Free / Pro 与本地发布

WindTorrent 从同一 Flutter 代码库构建两个可同时安装的 Google Play 应用：

| Edition | applicationId | 广告 | 许可 |
| --- | --- | --- | --- |
| Free | `com.hienao.windtorrent` | 原生 Google Mobile Ads + UMP | 无 |
| Pro | `com.hienao.windtorrent.pro` | 不包含广告 SDK | Google Play 应用许可 |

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

脚本会在上传前运行 Analyze、Flutter 测试、Release APK/AAB 构建，并审计 Pro 的运行时
依赖、DEX 和合并 Manifest。Pro 中出现 Mobile Ads、UMP、Ads Identifier、AdMob metadata 或广告权限时
发布会立即失败。

## 发布外部配置

1. 在 Play Console 创建 `com.hienao.windtorrent.pro` 付费应用。
2. 为 Pro 取得应用专属 Google Play Licensing RSA 公钥。
3. 停止销售旧 `remove_ads` 商品。
4. 删除已部署的 `windtorrent-purchase-verifier` Worker。
5. 在 MyPlayAppPages 的 Markdown 源文件中更新 Free/Pro 商店链接和隐私披露，然后构建发布。

GitHub Actions 不参与检查、构建或发布；所有发布动作都从本机执行。
