import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:get_storage/get_storage.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/core/utils/log.dart';
import 'package:windwalker/core/utils/review_manager.dart';
import 'package:windwalker/models/downloader.dart';
import 'package:windwalker/services/analytics_service.dart';
import 'package:windwalker/models/downloader_speed_config.dart';
import 'package:windwalker/models/speed_config_descriptor.dart';
import 'package:windwalker/services/aria2_service.dart';
import 'package:windwalker/services/base_downloader_service.dart';
import 'package:windwalker/services/connection_result.dart';
import 'package:windwalker/services/qbit_service.dart';
import 'package:windwalker/services/transmission_service.dart';

typedef DownloaderEventTracker =
    Future<void> Function(String name, {Map<String, Object>? params});

/// 下载器管理控制器
/// 按照 flutter-managing-state skill 规范使用 ChangeNotifier 实现 MVVM
class DownloaderController extends ChangeNotifier {
  static const String _storageKey = 'downloaders';

  final GetStorage _storage;

  // observable 状态
  List<Downloader> _downloaders = [];
  bool _isLoading = false;
  bool _isRefreshingStatus = false;
  Future<void>? _localLoadFuture;
  Future<void>? _loadAndRefreshFuture;
  Future<void>? _statusRefreshFuture;

  bool _notifyScheduled = false;
  final Map<String, int> _statusFailureCount = {};
  static const int _offlineFailureThreshold = 3;

  /// 构造函数 - 不执行任何初始化操作
  DownloaderController({
    GetStorage? storage,
    DownloaderEventTracker? eventTracker,
  }) : _storage = storage ?? GetStorage(),
       _eventTracker = eventTracker ?? AnalyticsService.instance.track;

  final DownloaderEventTracker _eventTracker;

  void _notifySafely() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      notifyListeners();
      return;
    }

    if (_notifyScheduled) return;
    _notifyScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _notifyScheduled = false;
      notifyListeners();
    });
  }

  /// 初始化 - 应在 UI 层调用
  ///
  /// 全局实时轮询由 `RealtimeSyncController` 接管。
  /// 本方法只负责加载本地配置，确保首页可以先展示已有下载器。
  void init() {
    _isLoading = _downloaders.isEmpty;
    _notifySafely();
    unawaited(
      loadLocalDownloaders().whenComplete(() {
        _isLoading = false;
        _notifySafely();
        unawaited(_syncDownloaderUserProperties());
      }),
    );
  }

  /// 兼容空操作：全局轮询已迁移至 `RealtimeSyncController`。
  ///
  /// 保留方法签名以兼容旧测试桩与历史调用点；不再持有 timer。
  @Deprecated('全局轮询已迁移至 RealtimeSyncController，调用本方法无效果')
  void stopPeriodicRefresh() {}

  // Getters
  List<Downloader> get downloaders => List.unmodifiable(_downloaders);
  bool get isLoading => _isLoading;
  bool get isRefreshingStatus => _isRefreshingStatus;

  /// 仅用于测试：直接覆盖下载器列表（跳过存储加载）。
  @visibleForTesting
  void setTestDownloadersForTest(List<Downloader> downloaders) {
    _downloaders = List<Downloader>.from(downloaders);
  }

  /// 从本地存储加载下载器配置。
  ///
  /// 已存在的运行时状态会按 ID 保留，避免下拉刷新时先把所有下载器闪成离线。
  Future<void> loadLocalDownloaders() {
    return _localLoadFuture ??= _readLocalDownloaders().whenComplete(() {
      _localLoadFuture = null;
    });
  }

  Future<void> _readLocalDownloaders() async {
    try {
      final data = _storage.read<List>(_storageKey);
      final runtimeById = {for (final item in _downloaders) item.id: item};
      final stored = (data ?? const <dynamic>[])
          .map((e) => Downloader.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      _downloaders = stored.map((item) {
        final runtime = runtimeById[item.id];
        if (runtime == null) return item;
        return item.copyWith(
          status: runtime.status,
          taskCount: runtime.taskCount,
          downloadSpeed: runtime.downloadSpeed,
          uploadSpeed: runtime.uploadSpeed,
          taskStats: runtime.taskStats,
        );
      }).toList();
      _notifySafely();
    } catch (e) {
      Log.e('加载下载器失败: $e', error: e);
      rethrow;
    }
  }

  /// 下载器页刷新：先回写本地配置，再仅探测连接状态。
  ///
  /// 不获取任务列表；任务数据继续由全局实时同步维护。
  Future<void> loadDownloaders() {
    return _loadAndRefreshFuture ??= _loadThenRefreshStatus().whenComplete(() {
      _loadAndRefreshFuture = null;
    });
  }

  Future<void> _loadThenRefreshStatus() async {
    await loadLocalDownloaders();
    await refreshAllStatus();
  }

  /// 保存下载器列表
  Future<void> _saveDownloaders() async {
    await _storage.write(
      _storageKey,
      _downloaders.map((e) => e.toJson()).toList(),
    );
  }

  /// 并发探测所有下载器状态，全部完成后一次性更新统一状态源。
  Future<void> refreshAllStatus() {
    return _statusRefreshFuture ??= _runStatusRefresh().whenComplete(() {
      _statusRefreshFuture = null;
    });
  }

  Future<void> _runStatusRefresh() async {
    _isRefreshingStatus = true;
    _notifySafely();
    try {
      final ids = _downloaders.map((item) => item.id).toList(growable: false);
      final results = await Future.wait(ids.map(_probeStatus));
      for (final probe in results) {
        _applyConnectionResult(probe.id, probe.result, notify: false);
      }
    } finally {
      _isRefreshingStatus = false;
      _notifySafely();
    }
  }

  /// 刷新单个下载器状态
  Future<void> refreshStatus(String id, {bool notify = true}) async {
    final probe = await _probeStatus(id);
    _applyConnectionResult(probe.id, probe.result, notify: notify);
  }

  Future<_ConnectionProbe> _probeStatus(String id) async {
    final downloader = getDownloader(id);
    if (downloader == null) {
      return _ConnectionProbe(
        id,
        const ConnectionFailure(
          ConnectionFailureCategory.unknown,
          'Downloader no longer exists',
        ),
      );
    }
    try {
      return _ConnectionProbe(
        id,
        await testConnection(downloader).timeout(const Duration(seconds: 10)),
      );
    } catch (e, st) {
      Log.e('下载器状态探测失败: ${downloader.name}', error: e, stackTrace: st);
      return _ConnectionProbe(
        id,
        ConnectionFailure(ConnectionFailureCategory.networkError, '$e'),
      );
    }
  }

  void _applyConnectionResult(
    String id,
    ConnectionResult result, {
    required bool notify,
  }) {
    if (result is ConnectionSuccess) {
      reportConnectionSuccess(
        id,
        version: result.serverVersion,
        notify: notify,
      );
      return;
    }
    reportConnectionFailure(id, notify: notify);
  }

  /// 全 App 唯一的连接成功写入口。
  void reportConnectionSuccess(
    String id, {
    String? version,
    int? downloadSpeed,
    int? uploadSpeed,
    int? taskCount,
    bool notify = true,
  }) {
    final index = _downloaders.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final downloader = _downloaders[index];
    _statusFailureCount[id] = 0;
    _downloaders[index] = downloader.copyWith(
      status: DownloaderStatus.online,
      version: version,
      downloadSpeed: downloadSpeed,
      uploadSpeed: uploadSpeed,
      taskCount: taskCount,
    );
    _trackStatusChanged(
      downloader.type,
      downloader.status,
      DownloaderStatus.online,
      0,
    );
    if (notify) _notifySafely();
  }

  /// 全 App 唯一的连接失败写入口；连续失败达到阈值后标记离线。
  bool reportConnectionFailure(String id, {bool notify = true}) {
    final index = _downloaders.indexWhere((item) => item.id == id);
    if (index == -1) return false;
    final downloader = _downloaders[index];
    final failCount = (_statusFailureCount[id] ?? 0) + 1;
    _statusFailureCount[id] = failCount;
    if (failCount >= _offlineFailureThreshold) {
      _downloaders[index] = downloader.copyWith(
        status: DownloaderStatus.offline,
        downloadSpeed: 0,
        uploadSpeed: 0,
        taskCount: 0,
      );
      _trackStatusChanged(
        downloader.type,
        downloader.status,
        DownloaderStatus.offline,
        failCount,
      );
    }
    if (notify) _notifySafely();
    return _downloaders[index].status == DownloaderStatus.offline;
  }

  /// 测试连接
  Future<ConnectionResult> testConnection(Downloader downloader) async {
    final service = _createService(downloader);
    return await service.testConnection();
  }

  /// 创建服务
  DownloaderService _createService(Downloader downloader) {
    switch (downloader.type) {
      case DownloaderType.aria2:
        return Aria2Service(downloader);
      case DownloaderType.qbittorrent:
        return QBitService(downloader);
      case DownloaderType.transmission:
        return TransmissionService(downloader);
    }
  }

  /// 添加下载器（硬门禁：连接失败或版本不符均不保存）
  Future<ConnectionResult> addDownloader(Downloader downloader) async {
    late final ConnectionResult result;
    try {
      result = await testConnection(downloader);
    } catch (e, st) {
      Log.e('添加下载器连接测试异常', error: e, stackTrace: st);
      await _eventTracker(
        'downloader_add_result',
        params: <String, Object>{
          'result': 'failed',
          'type': downloader.type.name,
          'failure_category': 'unknown',
          'error_type': e.runtimeType.toString(),
          'use_https': downloader.useHttps,
        },
      );
      rethrow;
    }
    if (result is ConnectionSuccess) {
      _downloaders.add(
        downloader.copyWith(
          status: DownloaderStatus.online,
          version: result.serverVersion,
        ),
      );
      await _saveDownloaders();
      _notifySafely();
      await _eventTracker(
        'downloader_add_result',
        params: <String, Object>{
          'result': 'success',
          'type': downloader.type.name,
          'use_https': downloader.useHttps,
        },
      );
      await _syncDownloaderUserProperties();
    } else {
      final category = result is ConnectionFailure
          ? _failureCategoryName(result.category)
          : 'unknown';
      await _eventTracker(
        'downloader_add_result',
        params: <String, Object>{
          'result': 'failed',
          'type': downloader.type.name,
          'failure_category': category,
          'use_https': downloader.useHttps,
        },
      );
    }
    return result;
  }

  /// 更新下载器（硬门禁：连接失败或版本不符不更新）
  Future<ConnectionResult> updateDownloader(Downloader downloader) async {
    late final ConnectionResult result;
    try {
      result = await testConnection(downloader);
    } catch (e, st) {
      Log.e('更新下载器连接测试异常', error: e, stackTrace: st);
      await _eventTracker(
        'downloader_update_result',
        params: <String, Object>{
          'result': 'failed',
          'type': downloader.type.name,
          'failure_category': 'unknown',
          'error_type': e.runtimeType.toString(),
          'use_https': downloader.useHttps,
        },
      );
      rethrow;
    }
    if (result is ConnectionSuccess) {
      final updated = downloader.copyWith(
        status: DownloaderStatus.online,
        version: result.serverVersion,
      );
      final index = _downloaders.indexWhere((d) => d.id == downloader.id);
      if (index != -1) {
        _downloaders[index] = updated;
        await _saveDownloaders();
        _notifySafely();
        await _eventTracker(
          'downloader_update_result',
          params: <String, Object>{
            'result': 'success',
            'type': downloader.type.name,
            'use_https': downloader.useHttps,
          },
        );
        await _syncDownloaderUserProperties();
      }
    } else {
      final category = result is ConnectionFailure
          ? _failureCategoryName(result.category)
          : 'unknown';
      await _eventTracker(
        'downloader_update_result',
        params: <String, Object>{
          'result': 'failed',
          'type': downloader.type.name,
          'failure_category': category,
          'use_https': downloader.useHttps,
        },
      );
    }
    return result;
  }

  /// 删除下载器
  Future<void> removeDownloader(String id) async {
    final downloader = getDownloader(id);
    final type = downloader?.type.name ?? 'unknown';

    _downloaders.removeWhere((d) => d.id == id);
    _statusFailureCount.remove(id);
    await _saveDownloaders();
    _notifySafely();

    await _eventTracker(
      'downloader_remove',
      params: <String, Object>{'type': type},
    );
    await _syncDownloaderUserProperties();
  }

  /// 上报下载器状态翻转事件（仅 online↔offline 翻转时触发）。
  void _trackStatusChanged(
    DownloaderType type,
    DownloaderStatus previous,
    DownloaderStatus current,
    int consecutiveFailures,
  ) {
    if (previous == current) return;
    final transition = current == DownloaderStatus.online
        ? 'offline_to_online'
        : 'online_to_offline';
    _eventTracker(
      'downloader_status_changed',
      params: <String, Object>{
        'type': type.name,
        'transition': transition,
        'consecutive_failures': consecutiveFailures,
      },
    );
  }

  /// 将 ConnectionFailureCategory 映射为埋点友好的字符串。
  String _failureCategoryName(ConnectionFailureCategory c) {
    switch (c) {
      case ConnectionFailureCategory.versionUnsupported:
        return 'version_unsupported';
      case ConnectionFailureCategory.authFailed:
        return 'auth';
      case ConnectionFailureCategory.networkError:
        return 'network';
      case ConnectionFailureCategory.unknown:
        return 'unknown';
    }
  }

  /// 同步下载器画像到 user_property。
  Future<void> _syncDownloaderUserProperties() async {
    final count = _downloaders.length;
    final types = _downloaders.map((d) => d.type.name).toSet();
    final typeLabel = count == 0
        ? 'none'
        : types.length == 1
        ? types.first
        : 'multiple';
    final hasOnline = _downloaders.any(
      (d) => d.status == DownloaderStatus.online,
    );

    await AnalyticsService.instance.setUserProperty(
      'downloader_count',
      count.toString(),
    );
    await AnalyticsService.instance.setUserProperty(
      'downloader_types',
      typeLabel,
    );
    await AnalyticsService.instance.setUserProperty(
      'has_online_downloader',
      hasOnline.toString(),
    );
  }

  /// 根据ID获取下载器
  Downloader? getDownloader(String id) {
    return _downloaders.where((d) => d.id == id).firstOrNull;
  }

  // ── 备份导出 / 原子替换 / 回滚快照 ──────────────────────────────

  /// 导出当前下载器列表为 JSON（供备份使用）。
  List<Map<String, dynamic>> exportDownloadersForBackup() {
    return _downloaders.map((e) => e.toJson()).toList(growable: false);
  }

  /// 原子全量替换下载器列表（备份恢复入口）。
  ///
  /// 替换前自动保存回滚快照，失败时快照可用。
  Future<void> replaceAllDownloadersFromBackup({
    required List<Downloader> downloaders,
    required String sourceBackupId,
  }) async {
    await saveRollbackSnapshot(sourceBackupId: sourceBackupId);
    _downloaders = List<Downloader>.from(downloaders);
    await _saveDownloaders();
    _notifySafely();
  }

  /// 保存回滚快照到本地存储。
  Future<void> saveRollbackSnapshot({required String sourceBackupId}) async {
    await _storage.write('downloaders_import_rollback_snapshot', {
      'sourceBackupId': sourceBackupId,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'downloaders': _downloaders.map((e) => e.toJson()).toList(),
    });
  }

  /// 回滚快照是否存在（UI 用于决定是否显示"撤销"按钮）。
  bool get hasRollbackSnapshot =>
      _storage.read<Map>('downloaders_import_rollback_snapshot') != null;

  /// 恢复回滚快照。
  ///
  /// 返回 true 表示恢复成功，false 表示无快照可恢复。
  Future<bool> restoreRollbackSnapshot() async {
    final json = _storage.read<Map>('downloaders_import_rollback_snapshot');
    if (json == null) return false;
    _downloaders = (json['downloaders'] as List<dynamic>)
        .map((e) => Downloader.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    await _storage.remove('downloaders_import_rollback_snapshot');
    await _saveDownloaders();
    _notifySafely();
    return true;
  }

  /// 根据类型获取下载器
  List<Downloader> getDownloadersByType(DownloaderType type) {
    return _downloaders.where((d) => d.type == type).toList();
  }

  /// 获取速度配置描述符
  SpeedConfigDescriptor? getSpeedConfigDescriptor(String downloaderId) {
    final downloader = getDownloader(downloaderId);
    if (downloader == null) return null;
    final service = _createService(downloader);
    return service.getSpeedConfigDescriptor();
  }

  /// 获取下载器速度配置
  ///
  /// catch 作为翻译层：service 异常 → null（失败信号）+ 日志。
  Future<DownloaderSpeedConfig?> getSpeedConfig(String downloaderId) async {
    final downloader = getDownloader(downloaderId);
    if (downloader == null) return null;
    final service = _createService(downloader);
    try {
      return await service.getSpeedConfig();
    } catch (e) {
      Log.e('获取速度配置失败', error: e);
      return null;
    }
  }

  /// 设置下载器速度配置
  ///
  /// catch 作为翻译层：service 异常 → false（失败信号）+ 日志。
  Future<bool> setSpeedConfig(
    String downloaderId,
    DownloaderSpeedConfig config,
  ) async {
    final downloader = getDownloader(downloaderId);
    if (downloader == null) return false;
    final service = _createService(downloader);
    try {
      return await service.setSpeedConfig(config);
    } catch (e) {
      Log.e('设置速度配置失败', error: e);
      return false;
    }
  }

  /// 获取全局统计（异步，需要先调用 refreshGlobalStats）
  Map<String, int> get globalStats {
    return _globalStatsCache;
  }

  Map<String, int> _globalStatsCache = {
    'downloading': 0,
    'waiting': 0,
    'paused': 0,
    'seeding': 0,
    'completed': 0,
    'error': 0,
    'total': 0,
    'totalSpeed': 0,
    'uploadSpeed': 0,
    'uploading': 0,
    'downloaderCount': 0,
    'onlineCount': 0,
  };

  /// 刷新全局统计（从所有在线下载器获取真实任务数据）
  ///
  /// 单个下载器获取失败不影响全局统计（合理的故障隔离）。
  Future<void> refreshGlobalStats() async {
    Log.i(
      'refreshGlobalStats: starting for ${_downloaders.length} downloaders',
    );

    int downloading = 0;
    int waiting = 0;
    int paused = 0;
    int completed = 0;
    int error = 0;
    int seeding = 0;
    int total = 0;
    int totalSpeed = 0;
    int uploadSpeed = 0;

    for (int i = 0; i < _downloaders.length; i++) {
      final d = _downloaders[i];
      if (d.status == DownloaderStatus.online) {
        final service = _createService(d);
        try {
          final tasks = await service.getTasks();
          total += tasks.length;

          // 单个下载器的分类统计
          int dDownloading = 0;
          int dWaiting = 0;
          int dPaused = 0;
          int dSeeding = 0;
          int dCompleted = 0;
          int dError = 0;

          for (final task in tasks) {
            switch (task.status) {
              case TaskStatus.downloading:
                dDownloading++;
                downloading++;
                totalSpeed += task.downloadSpeed;
                break;
              case TaskStatus.waiting:
                dWaiting++;
                waiting++;
                break;
              case TaskStatus.paused:
                dPaused++;
                paused++;
                break;
              case TaskStatus.seeding:
                dSeeding++;
                seeding++;
                uploadSpeed += task.uploadSpeed;
                break;
              case TaskStatus.completed:
              case TaskStatus.removed:
                dCompleted++;
                completed++;
                break;
              case TaskStatus.error:
                dError++;
                error++;
                break;
              default:
                break;
            }
          }

          // 存储单个下载器的分类统计
          _downloaders[i] = d.copyWith(
            taskStats: {
              'downloading': dDownloading,
              'waiting': dWaiting,
              'paused': dPaused,
              'seeding': dSeeding,
              'completed': dCompleted,
              'error': dError,
            },
            taskCount: tasks.length,
          );
        } catch (e) {
          Log.e('Failed to get tasks from ${d.name}', error: e);
        }
      } else {
        // 离线下载器清空统计
        if (d.taskStats.isNotEmpty) {
          _downloaders[i] = d.copyWith(taskStats: {});
        }
      }
    }

    Log.i(
      'refreshGlobalStats: done - total=$total, downloading=$downloading, seeding=$seeding, completed=$completed',
    );

    _globalStatsCache = {
      'downloading': downloading,
      'waiting': waiting,
      'paused': paused,
      'completed': completed,
      'error': error,
      'seeding': seeding,
      'total': total,
      'totalSpeed': totalSpeed,
      'uploadSpeed': uploadSpeed,
      'downloaderCount': _downloaders.length,
      'onlineCount': _downloaders
          .where((d) => d.status == DownloaderStatus.online)
          .length,
    };

    unawaited(
      _recordReviewSignalsAfterStats(
        completedTaskCount: completed,
        errorTaskCount: error,
      ),
    );

    final hasActive = downloading > 0 || waiting > 0;
    unawaited(
      AnalyticsService.instance.setUserProperty(
        'has_active_task',
        hasActive.toString(),
      ),
    );

    _notifySafely();
  }

  Future<void> _recordReviewSignalsAfterStats({
    required int completedTaskCount,
    required int errorTaskCount,
  }) async {
    if (_downloaders.isEmpty) return;

    final reviewManager = ReviewManager();
    await reviewManager.recordCompletedTaskSeenAndMaybeRequestReview(
      completedTaskCount: completedTaskCount,
    );
    await reviewManager.recordHealthyUsageDayAndMaybeRequestReview(
      hasErrorState:
          errorTaskCount > 0 ||
          _downloaders.any((d) => d.status != DownloaderStatus.online),
    );
  }
}

class _ConnectionProbe {
  const _ConnectionProbe(this.id, this.result);

  final String id;
  final ConnectionResult result;
}
