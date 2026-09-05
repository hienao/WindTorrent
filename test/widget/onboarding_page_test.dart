import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:windwalker/features/home/presentation/widgets/neo_home_shell.dart';
import 'package:windwalker/features/home/presentation/pages/profile_tab.dart';
import 'package:windwalker/features/onboarding/presentation/controllers/onboarding_controller.dart';
import 'package:windwalker/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:windwalker/features/onboarding/presentation/widgets/onboarding_coachmark.dart';

import '../helpers/fake_onboarding.dart';
import 'test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'getApplicationDocumentsDirectory' ||
                methodCall.method == 'getApplicationSupportDirectory') {
              return '/tmp/test_windwalker_onboarding';
            }
            return null;
          },
        );
    await GetStorage.init('test_windwalker_onboarding');
  });

  testWidgets('shows three pages and completes into downloader guidance', (
    tester,
  ) async {
    final preferences = MemoryOnboardingPreferences();
    final onboarding = OnboardingController(
      preferences: preferences,
      eventTracker: OnboardingEventRecorder().track,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        onboardingController: onboarding,
        initialLocation: '/onboarding',
      ),
    );
    await tester.pump();

    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(find.text('One app for every download task'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Connect your downloader'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-primary')));
    await tester.pumpAndSettle();
    expect(find.text('Ready to take control'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-primary')));
    await tester.pumpAndSettle();

    expect(onboarding.shouldShowOnboarding, isFalse);
    expect(find.byType(OnboardingCoachmark), findsOneWidget);
    expect(find.text('Add your first downloader'), findsOneWidget);
  });

  testWidgets('skip records skipped state and opens downloader tab', (
    tester,
  ) async {
    final onboarding = OnboardingController(
      preferences: MemoryOnboardingPreferences(),
      eventTracker: OnboardingEventRecorder().track,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        onboardingController: onboarding,
        initialLocation: '/onboarding',
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pumpAndSettle();

    expect(onboarding.finishReason, OnboardingFinishReason.skipped);
    expect(find.text('Downloaders'), findsWidgets);
    expect(find.text('Add your first downloader'), findsOneWidget);
  });

  testWidgets('preview closes without changing completion state', (
    tester,
  ) async {
    final onboarding = OnboardingController(
      preferences: MemoryOnboardingPreferences(),
      eventTracker: OnboardingEventRecorder().track,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        onboardingController: onboarding,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final myTab = find.descendant(
      of: find.byType(NeoHomeTabBar),
      matching: find.widgetWithText(GestureDetector, 'Mine'),
    );
    await tester.tap(myTab);
    await tester.pumpAndSettle();
    await tester.drag(
      find.descendant(
        of: find.byType(ProfileTab),
        matching: find.byType(ListView),
      ),
      const Offset(0, -260),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usage guide'));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-close')));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingPage), findsNothing);
    expect(onboarding.shouldShowOnboarding, isTrue);
  });

  testWidgets('compact phone layout has no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        onboardingController: OnboardingController(
          preferences: MemoryOnboardingPreferences(),
          eventTracker: OnboardingEventRecorder().track,
        ),
        initialLocation: '/onboarding',
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(OnboardingPage), findsOneWidget);
  });

  testWidgets('first downloader completion reveals add-task guidance', (
    tester,
  ) async {
    final downloader = MockDownloaderController();
    final onboarding = OnboardingController(
      preferences: MemoryOnboardingPreferences({
        OnboardingController.versionKey: OnboardingController.currentVersion,
      }),
      eventTracker: OnboardingEventRecorder().track,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: downloader,
        onboardingController: onboarding,
        initialLocation: '/?onboarding=1',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add your first downloader'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('coachmark-action')));
    await tester.pumpAndSettle();

    downloader.testDownloaders = [createTestDownloader(taskCount: 0)];
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Add your first task'), findsOneWidget);
    expect(onboarding.shouldShowAddTaskCoachmark, isFalse);
  });

  testWidgets('startup routes unfinished users to onboarding', (tester) async {
    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        onboardingController: OnboardingController(
          preferences: MemoryOnboardingPreferences(),
          eventTracker: OnboardingEventRecorder().track,
        ),
        initialLocation: '/startup',
      ),
    );

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump();

    expect(find.byType(OnboardingPage), findsOneWidget);
  });

  testWidgets('startup routes completed users to the regular home', (
    tester,
  ) async {
    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        onboardingController: OnboardingController(
          preferences: MemoryOnboardingPreferences({
            OnboardingController.versionKey:
                OnboardingController.currentVersion,
          }),
          eventTracker: OnboardingEventRecorder().track,
        ),
        initialLocation: '/startup',
      ),
    );

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.text('Overview'), findsWidgets);
    expect(find.byType(OnboardingCoachmark), findsNothing);
  });
}
