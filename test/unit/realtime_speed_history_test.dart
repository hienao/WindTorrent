import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/features/home/presentation/controllers/speed_history_store.dart';
import 'package:windwalker/features/realtime/presentation/controllers/realtime_sync_controller.dart';
import 'package:windwalker/models/aria2_realtime_snapshot.dart';
import 'package:windwalker/models/downloader.dart';
import 'package:windwalker/models/transmission_realtime_snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final downloaders = [
    for (final type in DownloaderType.values)
      Downloader(
        id: type.name,
        name: type.name,
        type: type,
        host: 'localhost',
        port: 1234,
      ),
  ];

  test(
    'all three protocols feed the same history; unchanged qBit delta is sampled',
    () async {
      var now = DateTime(2026, 9, 21);
      var qbitCalls = 0;
      final controller = RealtimeSyncController(
        speedHistory: SpeedHistoryStore(clock: () => now),
        qbitPollerFactory: (_, rid) async {
          qbitCalls++;
          return qbitCalls == 1
              ? {
                  'rid': 1,
                  'full_update': true,
                  'server_state': {'dl_info_speed': 100, 'up_info_speed': 10},
                  'torrents': {},
                }
              : {'rid': 1};
        },
        transmissionPollerFactory: (d) async =>
            TransmissionRealtimeSnapshot.fromRpc(
              downloaderId: d.id,
              torrents: [
                {
                  'id': 1,
                  'name': 'file',
                  'status': 4,
                  'rateDownload': 200,
                  'rateUpload': 20,
                },
              ],
            ),
        aria2PollerFactory: (d) async => Aria2RealtimeSnapshot(
          downloaderId: d.id,
          tasks: const [],
          downloadSpeed: 300,
          uploadSpeed: 30,
        ),
      )..debugBindDownloaders(downloaders);
      addTearDown(controller.dispose);
      await controller.refreshNow();
      expect(controller.speedHistory.current.download, 600);
      expect(controller.speedHistory.current.upload, 60);
      expect(controller.speedHistory.current.complete, true);
      now = now.add(const Duration(seconds: 5));
      await controller.refreshNow();
      expect(controller.speedHistory.frames.length, 2);
      expect(
        controller.speedHistory.frames.last.readings['qbittorrent']!.at,
        now,
      );
      expect(controller.speedHistory.current.download, 600);
    },
  );

  test(
    'one failure immediately removes the affected rate from total',
    () async {
      var fail = false;
      final d = downloaders.firstWhere((d) => d.type == DownloaderType.aria2);
      final controller = RealtimeSyncController(
        aria2PollerFactory: (d) async {
          if (fail) throw StateError('offline');
          return Aria2RealtimeSnapshot(
            downloaderId: d.id,
            tasks: const [],
            downloadSpeed: 300,
            uploadSpeed: 30,
          );
        },
      )..debugBindDownloaders([d]);
      addTearDown(controller.dispose);
      await controller.refreshNow();
      expect(controller.speedHistory.current.download, 300);
      fail = true;
      await controller.refreshNow();
      expect(controller.speedHistory.current.download, isNull);
    },
  );

  test(
    'late reply after deletion cannot resurrect downloader history',
    () async {
      final pending = Completer<Aria2RealtimeSnapshot>();
      final d = downloaders.firstWhere((d) => d.type == DownloaderType.aria2);
      final controller = RealtimeSyncController(
        aria2PollerFactory: (_) => pending.future,
      )..debugBindDownloaders([d]);
      addTearDown(controller.dispose);
      final poll = controller.refreshNow();
      controller.debugBindDownloaders([]);
      pending.complete(
        Aria2RealtimeSnapshot(
          downloaderId: d.id,
          tasks: const [],
          downloadSpeed: 300,
          uploadSpeed: 30,
        ),
      );
      await poll;
      expect(controller.speedHistory.current.download, isNull);
      expect(controller.aria2Snapshot(d.id), isNull);
    },
  );

  testWidgets(
    'background in-flight reply discarded; timer expires hung request',
    (tester) async {
      var now = DateTime(2026, 9, 21);
      final pending = Completer<Aria2RealtimeSnapshot>();
      var calls = 0;
      final d = downloaders.firstWhere((d) => d.type == DownloaderType.aria2);
      final controller = RealtimeSyncController(
        speedHistory: SpeedHistoryStore(clock: () => now),
        aria2PollerFactory: (d) async {
          calls++;
          if (calls > 1) return pending.future;
          return Aria2RealtimeSnapshot(
            downloaderId: d.id,
            tasks: const [],
            downloadSpeed: 300,
            uploadSpeed: 30,
          );
        },
      )..debugBindDownloaders([d]);
      controller.start();
      await tester.pump();
      expect(controller.speedHistory.current.download, 300);
      now = now.add(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
      expect(controller.speedHistory.frames.last.download, isNull);
      controller.didChangeAppLifecycleState(AppLifecycleState.paused);
      pending.complete(
        Aria2RealtimeSnapshot(
          downloaderId: d.id,
          tasks: const [],
          downloadSpeed: 999,
          uploadSpeed: 0,
        ),
      );
      await tester.pump();
      expect(controller.speedHistory.current.download, isNull);
      expect(controller.aria2Snapshot(d.id)!.downloadSpeed, 300);
      controller.dispose();
    },
  );
}
