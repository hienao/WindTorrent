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
import 'package:windwalker/models/task_batch.dart';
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

class _BatchFakeDownloaderService extends DownloaderService {
  _BatchFakeDownloaderService(
    super.downloader, {
    this.pauseFailures = const {},
  });

  final Set<String> pauseFailures;
  final List<String> pausedTaskIds = [];
  final List<String> resumedTaskIds = [];
  final List<String> removedTaskIds = [];
  int getTasksCalls = 0;

  @override
  Future<List<DownloadTask>> getTasks() async {
    getTasksCalls++;
    return const [];
  }

  @override
  Future<void> pauseTask(String taskId) async {
    if (pauseFailures.contains(taskId)) {
      throw DownloaderServiceException(
        'pause failed',
        category: DownloaderServiceErrorCategory.protocol,
      );
    }
    pausedTaskIds.add(taskId);
  }

  @override
  Future<void> resumeTask(String taskId) async {
    resumedTaskIds.add(taskId);
  }

  @override
  Future<void> removeTask(String taskId, {bool deleteFiles = false}) async {
    removedTaskIds.add(taskId);
  }

  @override
  Future<ConnectionResult> testConnection() => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> getGlobalStat() => throw UnimplementedError();

  @override
  Future<String> addTask(AddTaskRequest request) => throw UnimplementedError();

  @override
  Future<String> addDownload(String url, {String? savePath}) =>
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

      test('批量暂停按下载器分组、跳过不适用状态并且每组只刷新一次', () async {
        final recorder = _EventRecorder();
        final d1 = _testDownloader();
        final d2 = Downloader(
          id: 'd2',
          name: 'Transmission',
          type: DownloaderType.transmission,
          host: 'localhost',
          port: 9091,
        );
        final services = <String, _BatchFakeDownloaderService>{
          d1.id: _BatchFakeDownloaderService(d1),
          d2.id: _BatchFakeDownloaderService(d2),
        };
        final store = TaskDomainStore()
          ..debugSetTasksForDownloader('d1', [
            createTestTask(id: 't1', status: TaskStatus.downloading),
            createTestTask(id: 't2', status: TaskStatus.paused),
          ])
          ..debugSetTasksForDownloader('d2', [
            createTestTask(
              id: 't3',
              status: TaskStatus.waiting,
              downloaderId: 'd2',
            ),
          ]);
        final batchController = TaskController(
          taskDomainStore: store,
          eventTracker: recorder.track,
          serviceFactory: (downloader) => services[downloader.id]!,
        );
        final mockDc = MockDownloaderControllerForTask()
          ..setTestDownloadersForTest([d1, d2]);

        final result = await batchController
            .executeBatchAction(TaskBatchAction.pause, {
              const TaskRef(downloaderId: 'd1', taskId: 't1'),
              const TaskRef(downloaderId: 'd1', taskId: 't2'),
              const TaskRef(downloaderId: 'd2', taskId: 't3'),
            }, mockDc);

        expect(result.successCount, 2);
        expect(
          result.skipped,
          contains(const TaskRef(downloaderId: 'd1', taskId: 't2')),
        );
        expect(result.failureCount, 0);
        expect(services['d1']!.pausedTaskIds, ['t1']);
        expect(services['d2']!.pausedTaskIds, ['t3']);
        expect(services['d1']!.getTasksCalls, 1);
        expect(services['d2']!.getTasksCalls, 1);
        expect(recorder.events.single['name'], 'task_batch_action_result');
        expect(recorder.events.single['success_count'], 2);
        batchController.dispose();
      });

      test('批量操作保留精确的部分失败结果', () async {
        final downloader = _testDownloader();
        final service = _BatchFakeDownloaderService(
          downloader,
          pauseFailures: const {'t2'},
        );
        final store = TaskDomainStore()
          ..debugSetTasksForDownloader('d1', [
            createTestTask(id: 't1'),
            createTestTask(id: 't2'),
          ]);
        final batchController = TaskController(
          taskDomainStore: store,
          eventTracker: (_, {params}) async {},
          serviceFactory: (_) => service,
        );
        final mockDc = MockDownloaderControllerForTask()
          ..setTestDownloadersForTest([downloader]);

        final result = await batchController
            .executeBatchAction(TaskBatchAction.pause, {
              const TaskRef(downloaderId: 'd1', taskId: 't1'),
              const TaskRef(downloaderId: 'd1', taskId: 't2'),
            }, mockDc);

        expect(
          result.succeeded,
          contains(const TaskRef(downloaderId: 'd1', taskId: 't1')),
        );
        expect(
          result.failed,
          contains(const TaskRef(downloaderId: 'd1', taskId: 't2')),
        );
        expect(batchController.errorMessage, 'pause failed');
        expect(service.getTasksCalls, 1);
        batchController.dispose();
      });

      test('Aria2 批量删除文件会显式失败且不发送删除请求', () async {
        final downloader = _testDownloader();
        final service = _BatchFakeDownloaderService(downloader);
        final store = TaskDomainStore()
          ..debugSetTasksForDownloader('d1', [createTestTask(id: 't1')]);
        final batchController = TaskController(
          taskDomainStore: store,
          eventTracker: (_, {params}) async {},
          serviceFactory: (_) => service,
        );
        final mockDc = MockDownloaderControllerForTask()
          ..setTestDownloadersForTest([downloader]);

        final result = await batchController.executeBatchAction(
          TaskBatchAction.remove,
          {const TaskRef(downloaderId: 'd1', taskId: 't1')},
          mockDc,
          deleteFiles: true,
        );

        expect(result.failureCount, 1);
        expect(service.removedTaskIds, isEmpty);
        expect(service.getTasksCalls, 0);
        expect(batchController.errorMessage, contains('Aria2'));
        batchController.dispose();
      });
    });
  });
}
