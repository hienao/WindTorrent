# WindTorrent

多下载器管理工具，支持 Aria2、qBittorrent、Transmission。

## 项目结构

```
lib/
  core/
    constants/       # 应用常量
    theme/          # 主题 (Material 3 设计系统)
    utils/          # 工具类 (Log, ResponsiveLayout)
    router/         # 路由配置 (go_router)
  features/
    home/           # 首页 - 下载器列表
    tasks/          # 任务管理
    add_task/       # 添加任务
    downloaders/     # 下载器管理
    settings/       # 设置
  models/           # 数据模型
  services/         # API 服务
  app.dart          # 应用入口
  main.dart         # 主函数
```

## 技术栈

- **Flutter** 3.24.5
- **Provider** 状态管理 (flutter-managing-state)
- **go_router** 声明式路由 (flutter-implementing-navigation-and-routing)
- **GetStorage** 本地存储 (flutter-caching-data)

## 架构规范

本项目严格遵循 [Flutter Skills](https://github.com/flutter/skills) 最佳实践：

### ✅ flutter-architecting-apps
- **分层架构**: UI Layer (Presentation) / Logic Layer / Data Layer
- **单向数据流**: 状态从数据层流向 UI 层
- **单一数据源 (SSOT)**: Repository 模式管理数据

### ✅ flutter-managing-state
- **MVVM 模式**: 使用 Provider + ChangeNotifier
- **Unidirectional Data Flow**: 状态向下流动，事件向上流动
- **ViewModel**: 继承 ChangeNotifier，使用 notifyListeners() 触发重建

### ✅ flutter-building-forms
- **Form Widget**: 使用 GlobalKey<FormState> 管理表单状态
- **验证器**: TextFormField 配合 validator 回调
- **状态持久化**: 表单状态在验证过程中保持

### ✅ flutter-handling-http-and-json
- **HTTPS**: 所有网络请求使用 HTTPS
- **错误处理**: 验证 statusCode 并抛出明确异常
- **手动序列化**: 使用 dart:convert 进行 JSON 解析

### ✅ flutter-implementing-navigation-and-routing
- **go_router**: 声明式路由配置
- **深链接支持**: 通过路径参数和查询参数传递数据
- **嵌套路由**: 支持任务的嵌套路由

### ✅ flutter-theming-apps
- **Material 3**: 使用 useMaterial3: true
- **Design Tokens**: 定义 AppColors、AppSpacing、AppRadius
- **明暗主题**: 同时支持 lightTheme 和 darkTheme

### ✅ flutter-improving-accessibility
- **触摸目标**: 最小 48x48 像素触摸区域
- **语义标签**: 为图标按钮、空状态、卡片添加 Semantics
- **颜色对比度**: 符合 WCAG 4.5:1 标准

### ✅ flutter-caching-data
- **GetStorage**: 用于轻量级设置存储
- **本地缓存**: 下载器列表本地缓存

### ✅ flutter-testing-apps
- **单元测试**: test/unit/models_test.dart
- **Widget 测试**: test/widget/home_page_test.dart

## 日志系统

使用统一的 `Log` 工具类，支持 Android LogCat 和 iOS os_log：

```dart
Log.init(tag: 'WindTorrent');  // 在 main() 中初始化

Log.d('Debug message');        // Debug level
Log.i('Info message');         // Info level
Log.w('Warning message');      // Warning level
Log.e('Error', error: e, stackTrace: st);  // Error level
```

- **Debug 模式**: 使用 `debugPrint`
- **Release 模式**: 自动路由到 Android `Log.d/i/w/e` 或 iOS `os_log`
- **平台通道**: 通过 MethodChannel 与原生日志系统通信

## 支持的下载器

| 下载器 | 协议 | 端口 | 默认 |
|--------|------|------|------|
| Aria2 | JSON-RPC | 6800 | ✅ |
| qBittorrent | WebUI API | 8080 | ✅ |
| Transmission | JSON-RPC | 9091 | ✅ |

## 运行项目

```bash
# 获取依赖
flutter pub get

# 运行 Free / Pro
flutter run --flavor free
flutter run --flavor pro

# 运行测试
flutter test

# 构建 Debug APK
flutter build apk --debug --flavor free
flutter build apk --debug --flavor pro
```

Free 使用 `com.hienao.windtorrent` 并包含原生广告实现；Pro 使用
`com.hienao.windtorrent.pro`，不包含 Mobile Ads、UMP 或 Ads Identifier SDK。项目不使用 GitHub Actions，
所有检查、构建和 Play 发布均在本机执行。

## 发布前：版本号调整（Google Play）

Android 版本号现在由 Flutter 默认机制注入，直接来自 `pubspec.yaml`。  
发布前只需要修改这一个字段：

1. `pubspec.yaml`
- `version: x.y.z+buildNumber`
- 示例：`version: 1.1.20+2026090606`

推荐规则：
- `versionName`（展示版本）使用语义化版本，如 `1.1.20`
- `versionCode`（构建号）必须严格递增，且不能重复
- Google Play 允许的 `versionCode` 最大值是 **2100000000**
- 从两个 Play 应用已经使用的最高值开始，每次发布只增加 `1`
- 不要再把日期、时间戳或语义版本编码到 `versionCode`；当前高位基数已经发布，不能降低或重置
- 发布脚本默认连续 `+1`。只有本地版本落后于已核实的 Play 远端最高值时，才可同时使用
  `--version-code CODE --allow-version-code-gap` 恢复到“远端最高值 + 1”

映射关系：
- `versionName` = `x.y.z`
- `versionCode` = `buildNumber`
- Android 构建脚本（`android/app/build.gradle`）会直接解析 `pubspec.yaml` 的 `version`，不会再依赖 `android/local.properties` 中的版本字段

本地发布命令（Google Play internal 内部测试）：
```bash
./scripts/release-play.sh 1.2.0 --edition all --track internal
```

完整环境变量、单版本构建和 Pro 广告 SDK 审计规则见
[`docs/EDITIONS_AND_RELEASE.md`](docs/EDITIONS_AND_RELEASE.md)。旧 `remove_ads` 内购、恢复购买和
Cloudflare 验单已经移除，不提供历史权益迁移。

发布规则：

- Free 与 Pro 共用 `pubspec.yaml` 中的版本名和构建号。
- Release 构建必须使用本地上传签名，并为目标 edition 提供广告或许可配置。
- 发布前脚本运行 Analyze、测试、APK/AAB 构建和 Pro 二进制审计。
- Play 服务账号凭证、签名文件和密码只保存在仓库外部。

## 开发

- `main` 分支：正式版，只接受 Release PR 合并
- `dev` 分支：日常开发版

---

> WindTorrent：统一管理下载任务
