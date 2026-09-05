import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/features/downloaders/presentation/controllers/downloader_controller.dart';
import 'package:windwalker/features/tasks/presentation/controllers/task_controller.dart';
import 'package:windwalker/features/tasks/presentation/controllers/task_domain_store.dart';
import 'package:windwalker/models/add_task_request.dart';
import 'package:windwalker/models/download_task.dart';
import 'package:windwalker/models/downloader.dart';
import 'package:windwalker/models/downloader_speed_config.dart';
import 'package:windwalker/models/speed_config_descriptor.dart';
import 'package:windwalker/services/base_downloader_service.dart';
import 'package:windwalker/services/connection_result.dart';
import 'package:windwalker/services/downloader_service_exception.dart';

/// 用于 TaskController 单元测试的最小化 Mock DownloaderController
/// 继承 DownloaderController 以确保类型兼容
class MockDownloaderControllerForTask extends DownloaderController {
  @override
  void init() {}

  @override
  Future<void> loadDownloaders() async {}

  @override
  Future<void> refreshAllStatus() async {}

  @override
  Future<void> refreshGlobalStats() async {}

  @override
  Future<void> refreshStatus(String id, {bool notify = true}) async {}
}

class _EventRecorder {
  final List<Map<String, Object>> events = [];

  Future<void> track(String name, {Map<String, Object>? params}) async {
    events.add(<String, Object>{'name': name, ...?params});
  }
}

class _FakeDownloaderService extends DownloaderService {
  _FakeDownloaderService(
    super.downloader, {
    required this.addResult,
    this.addError,
    this.refreshError,
  });

  final String addResult;
  final Object? addError;
  final Object? refreshError;

  @override
  Future<String> addTask(AddTaskRequest request) async {
    if (addError case final error?) throw error;
    return addResult;
  }

  @override
  Future<List<DownloadTask>> getTasks() async {
    if (refreshError case final error?) throw error;
    return const <DownloadTask>[];
  }

  @override
  Future<ConnectionResult> testConnection() => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> getGlobalStat() => throw UnimplementedError();

  @override
  Future<String> addDownload(String url, {String? savePath}) =>
      throw UnimplementedError();

  @override
  Future<void> pauseTask(String taskId) => throw UnimplementedError();

  @override
  Future<void> resumeTask(String taskId) => throw UnimplementedError();

  @override
  Future<void> removeTask(String taskId, {bool deleteFiles = false}) =>
      throw UnimplementedError();

  @override
  Future<DownloaderSpeedConfig> getSpeedConfig() => throw UnimplementedError();

  @override
  Future<bool> setSpeedConfig(DownloaderSpeedConfig config) =>
      throw UnimplementedError();

  @override
  SpeedConfigDescriptor getSpeedConfigDescriptor() =>
      throw UnimplementedError();

  @override
  Future<DownloadTask?> getTaskDetail(String taskId) =>
      throw UnimplementedError();
}

Downloader _testDownloader() => Downloader(
  id: 'd1',
  name: 'Test',
  type: DownloaderType.aria2,
  host: 'localhost',
  port: 6800,
);

/// 创建测试用 DownloadTask
DownloadTask createTestTask({
  String id = 'test-task',
  String name = 'Test Task',
  int downloadSpeed = 0,
  int uploadSpeed = 0,
  TaskStatus status = TaskStatus.downloading,
  String downloaderId = 'd1',
}) {
  return DownloadTask(
    id: id,
    gid: id,
    name: name,
    downloadSpeed: downloadSpeed,
    uploadSpeed: uploadSpeed,
    status: status,
    downloaderId: downloaderId,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'getApplicationDocumentsDirectory') {
              return '/tmp/test_windwalker';
            }
            if (methodCall.method == 'getApplicationSupportDirectory') {
              return '/tmp/test_windwalker';
            }
            return null;
          },
        );
    await GetStorage.init();
  });

  group('TaskController 共享状态', () {
    late TaskController controller;

    setUp(() {
      controller = TaskController();
    });

    tearDown(() {
      controller.dispose();
    });

    test('tasksForDownloader 应返回对应下载器缓存', () {
      controller.debugSetTasksForTest('d1', []);
      controller.debugSetTasksForTest('d2', []);

      expect(controller.tasksForDownloader('d1'), isA<List>());
      expect(controller.tasksForDownloader('d2'), isA<List>());
      // 未设置的下载器返回空列表
      expect(controller.tasksForDownloader('unknown'), isEmpty);
    });

    test('allTasks 应聚合所有下载器的任务并按速度排序', () {
      controller.debugSetTasksForTest('d1', [
        createTestTask(id: 't1', name: 'Task 1', downloadSpeed: 100),
      ]);
      controller.debugSetTasksForTest('d2', [
        createTestTask(id: 't2', name: 'Task 2', downloadSpeed: 500),
      ]);

      final all = controller.allTasks;
      expect(all.length, 2);
      // 按下载速度降序排列
      expect(all[0].downloadSpeed, 500);
      expect(all[1].downloadSpeed, 100);
    });

    test('isLoadingDownloader 应反映单个下载器的加载状态', () {
      expect(controller.isLoadingDownloader('d1'), isFalse);
    });

    test('isRefreshingAll 初始为 false', () {
      expect(controller.isRefreshingAll, isFalse);
    });

    test('TaskController 对 qBit / Transmission 读取委托给 TaskDomainStore', () {
      final store = TaskDomainStore();
      final storeController = TaskController(taskDomainStore: store);

      store.debugSetTasksForDownloader('q1', [
        DownloadTask(id: 'abc', gid: 'abc', name: 'demo', downloaderId: 'q1'),
      ]);

      expect(storeController.tasksForDownloader('q1').single.name, 'demo');
      expect(storeController.taskForDownloader('q1', 'abc')?.name, 'demo');
      expect(storeController.taskForDownloader('q1', 'missing'), isNull);
      // 未设置数据的下载器返回空
      expect(storeController.tasksForDownloader('unknown'), isEmpty);

      storeController.dispose();
    });

    group('共享任务操作入口', () {
      test('addTask 在 downloader 不存在时应返回 false 并记录失败原因', () async {
        final recorder = _EventRecorder();
        final trackedController = TaskController(eventTracker: recorder.track);
        final mockDc = MockDownloaderControllerForTask();
        final result = await trackedController.addTask(
          AddTaskRequest(
            downloaderId: 'nonexistent',
            url: 'http://example.com/file.zip',
            savePath: '/downloads',
          ),
          mockDc,
        );

        expect(result, isFalse);
        expect(recorder.events, hasLength(1));
        expect(recorder.events.single['name'], 'task_add_result');
        expect(recorder.events.single['result'], 'failed');
        expect(
          recorder.events.single['failure_category'],
          'downloader_not_found',
        );
        expect(recorder.events.single['uses_custom_location'], isTrue);
        expect(recorder.events.single.containsKey('has_save_path'), isFalse);
        trackedController.dispose();
      });

      test('添加成功后刷新失败不改变添加结果，并单独记录刷新失败', () async {
        final recorder = _EventRecorder();
        final downloader = _testDownloader();
        final refreshError = DownloaderServiceException(
          'private server response',
          category: DownloaderServiceErrorCategory.network,
        );
        final trackedController = TaskController(
          eventTracker: recorder.track,
          serviceFactory: (_) => _FakeDownloaderService(
            downloader,
            addResult: 'task-id',
            refreshError: refreshError,
          ),
        );
        final mockDc = MockDownloaderControllerForTask()
          ..setTestDownloadersForTest(<Downloader>[downloader]);

        final result = await trackedController.addTask(
          const AddTaskRequest(
            downloaderId: 'd1',
            url: 'http://example.com/file.zip',
            savePath: '/downloads',
          ),
          mockDc,
        );

        expect(result, isTrue);
        expect(recorder.events, hasLength(2));
        expect(recorder.events[0]['name'], 'task_add_result');
        expect(recorder.events[0]['result'], 'success');
        expect(recorder.events[0]['uses_custom_location'], isTrue);
        expect(recorder.events[1]['name'], 'task_list_refresh_result');
        expect(recorder.events[1]['result'], 'failed');
        expect(recorder.events[1]['failure_category'], 'network');
        expect(recorder.events[1]['error_type'], 'DownloaderServiceException');
        expect(
          recorder.events.expand((event) => event.values),
          isNot(contains('private server response')),
        );
        trackedController.dispose();
      });

      test('添加异常只记录归一化类别和异常类型', () async {
        final recorder = _EventRecorder();
        final downloader = _testDownloader();
        final trackedController = TaskController(
          eventTracker: recorder.track,
          serviceFactory: (_) => _FakeDownloaderService(
            downloader,
            addResult: '',
            addError: DownloaderServiceException(
              'private protocol payload',
              category: DownloaderServiceErrorCategory.protocol,
            ),
          ),
        );
        final mockDc = MockDownloaderControllerForTask()
          ..setTestDownloadersForTest(<Downloader>[downloader]);

        final result = await trackedController.addTask(
          const AddTaskRequest(
            downloaderId: 'd1',
            url: 'http://example.com/file.zip',
          ),
          mockDc,
        );

        expect(result, isFalse);
        expect(recorder.events.single['result'], 'failed');
        expect(recorder.events.single['failure_category'], 'protocol');
        expect(
          recorder.events.single['error_type'],
          'DownloaderServiceException',
        );
        expect(
          recorder.events.single.values,
          isNot(contains('private protocol payload')),
        );
        trackedController.dispose();
      });

      test('pauseTaskForDownloader 在 downloader 不存在时应安全返回', () async {
        final mockDc = MockDownloaderControllerForTask();
        // 不应抛异常
        await controller.pauseTaskForDownloader(
          'task-1',
          'nonexistent',
          mockDc,
        );
      });

      test('resumeTaskForDownloader 在 downloader 不存在时应安全返回', () async {
        final mockDc = MockDownloaderControllerForTask();
        await controller.resumeTaskForDownloader(
          'task-1',
          'nonexistent',
          mockDc,
        );
      });

      test('removeTaskForDownloader 在 downloader 不存在时应安全返回', () async {
        final mockDc = MockDownloaderControllerForTask();
        await controller.removeTaskForDownloader(
          'task-1',
          'nonexistent',
          mockDc,
        );
      });

      test(
        'hasActiveTransfers 为 true when downloading or waiting task exists',
        () {
          controller.debugSetTasksForTest('d1', [
            createTestTask(id: 't1', status: TaskStatus.downloading),
            createTestTask(id: 't2', status: TaskStatus.paused),
          ]);

          expect(controller.hasActiveTransfers, isTrue);
        },
      );
    });
  });
}
