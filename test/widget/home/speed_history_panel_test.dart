import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/core/theme/app_theme.dart';
import 'package:windwalker/features/home/presentation/controllers/speed_history_store.dart';
import 'package:windwalker/features/home/presentation/widgets/speed_history_panel.dart';
import 'package:windwalker/l10n/app_localizations.dart';
import 'package:windwalker/models/downloader.dart';

void main() {
  late DateTime now;
  late SpeedHistoryStore store;
  late List<Downloader> downloaders;
  setUp(() {
    now = DateTime(2026, 9, 21, 12);
    downloaders = List.generate(
      6,
      (i) => Downloader(
        id: '$i',
        name: 'NAS $i',
        type: DownloaderType.qbittorrent,
        host: 'localhost',
        port: 8080,
      ),
    );
    store = SpeedHistoryStore(clock: () => now)
      ..track(downloaders.map((d) => d.id));
  });
  tearDown(() => store.dispose());

  Future<void> pump(
    WidgetTester tester, {
    double width = 390,
    String locale = 'en',
    bool dark = false,
    double textScale = 1,
  }) async {
    tester.view.reset();
    tester.view.physicalSize = Size(width, 1800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale(locale),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 1800),
              textScaler: TextScaler.linear(textScale),
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SpeedHistoryPanel(
                  store: store,
                  downloaders: downloaders,
                  activeTasks: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty and unavailable never display fabricated zero total', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    await pump(tester);
    expect(find.text('Collecting speed history…'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('speed-history-total'))).data,
      '—',
    );
    store.record('0', download: 0, upload: 0);
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('speed-history-total'))).data,
      '0 KB/s',
    );
    store.unavailable('0');
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('speed-history-total'))).data,
      '—',
    );
  });

  testWidgets('expand, compare, inspect, range switch and selected deletion', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    for (var i = 0; i < 8; i++) {
      store.record('0', download: (i + 1) * 1024, upload: 100);
      now = now.add(const Duration(seconds: 5));
    }
    await pump(tester);
    expect(find.text('NAS 3'), findsNothing);
    await tester.tap(find.byKey(const Key('speed-history-expand')));
    await tester.pump();
    expect(find.text('NAS 5'), findsOneWidget);
    await tester.tap(find.byKey(const Key('speed-history-downloader-0')));
    await tester.pump();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('speed-history-chart')),
      const Offset(50, 0),
    );
    await tester.pump();
    expect(find.byKey(const Key('speed-history-inspection')), findsOneWidget);
    await tester.tap(find.byKey(const Key('speed-history-window-1')));
    await tester.pumpAndSettle();
    expect(find.text('1 min ago'), findsOneWidget);
    expect(find.byKey(const Key('speed-history-inspection')), findsNothing);
    downloaders.removeAt(0);
    store.track(downloaders.map((d) => d.id));
    await pump(tester);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final locale in ['en', 'zh', 'ja']) {
    for (final width in [320.0, 900.0, 1200.0]) {
      testWidgets(
        '$locale at $width, large text and dark theme has no overflow',
        (tester) async {
          addTearDown(tester.view.reset);
          downloaders[0] = Downloader(
            id: '0',
            name: 'Very long downloader name / 下载器名称测试',
            type: DownloaderType.aria2,
            host: 'localhost',
            port: 6800,
          );
          store.record('0', download: 999999999, upload: 99999999);
          await pump(
            tester,
            width: width,
            locale: locale,
            dark: true,
            textScale: 1.5,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
