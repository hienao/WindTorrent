import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/features/onboarding/presentation/controllers/onboarding_controller.dart';

import '../../../helpers/fake_onboarding.dart';

void main() {
  group('OnboardingController', () {
    test('new installation needs the current onboarding', () {
      final controller = OnboardingController(
        preferences: MemoryOnboardingPreferences(),
        eventTracker: OnboardingEventRecorder().track,
      );

      expect(controller.shouldShowOnboarding, isTrue);
      expect(controller.completedVersion, 0);
    });

    test('completion persists version and reason', () async {
      final preferences = MemoryOnboardingPreferences();
      final recorder = OnboardingEventRecorder();
      final controller = OnboardingController(
        preferences: preferences,
        eventTracker: recorder.track,
      );

      await controller.finish(OnboardingFinishReason.completed, step: 2);

      expect(controller.shouldShowOnboarding, isFalse);
      expect(controller.finishReason, OnboardingFinishReason.completed);
      expect(
        preferences.values[OnboardingController.versionKey],
        OnboardingController.currentVersion,
      );
      expect(
        preferences.values[OnboardingController.finishReasonKey],
        'completed',
      );
      expect(recorder.events.single.name, 'onboarding_completed');
      expect(recorder.events.single.params?['step'], 3);
    });

    test('older completed version shows onboarding again', () {
      final controller = OnboardingController(
        preferences: MemoryOnboardingPreferences({
          OnboardingController.versionKey:
              OnboardingController.currentVersion - 1,
        }),
        eventTracker: OnboardingEventRecorder().track,
      );

      expect(controller.shouldShowOnboarding, isTrue);
    });

    test('coachmarks are persisted independently', () async {
      final preferences = MemoryOnboardingPreferences();
      final controller = OnboardingController(
        preferences: preferences,
        eventTracker: OnboardingEventRecorder().track,
      );

      await controller.markDownloaderCoachmarkSeen();

      expect(controller.shouldShowDownloaderCoachmark, isFalse);
      expect(controller.shouldShowAddTaskCoachmark, isTrue);
      expect(
        preferences.values[OnboardingController.downloaderCoachmarkKey],
        isTrue,
      );
    });

    test('first downloader funnel events contain only guide metadata', () {
      final recorder = OnboardingEventRecorder();
      final controller = OnboardingController(
        preferences: MemoryOnboardingPreferences(),
        eventTracker: recorder.track,
      );

      controller.trackAddDownloaderClicked();
      controller.trackFirstDownloaderAdded();

      expect(recorder.events.map((event) => event.name), <String>[
        'onboarding_add_downloader_clicked',
        'onboarding_first_downloader_added',
      ]);
      expect(
        recorder.events.every(
          (event) =>
              event.params?.keys.toSet().containsAll({'version'}) == true,
        ),
        isTrue,
      );
    });
  });
}
