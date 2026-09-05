import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:windwalker/features/onboarding/data/onboarding_preferences.dart';
import 'package:windwalker/services/analytics_service.dart';

enum OnboardingFinishReason { completed, skipped }

typedef OnboardingEventTracker =
    Future<void> Function(String name, {Map<String, Object>? params});

/// App-wide onboarding state backed by versioned local preferences.
class OnboardingController extends ChangeNotifier {
  OnboardingController({
    OnboardingPreferences? preferences,
    OnboardingEventTracker? eventTracker,
  }) : _preferences = preferences ?? GetStorageOnboardingPreferences(),
       _eventTracker = eventTracker ?? AnalyticsService.instance.track {
    _load();
  }

  static const int currentVersion = 1;
  static const String versionKey = 'onboarding_version';
  static const String finishReasonKey = 'onboarding_finished_reason';
  static const String downloaderCoachmarkKey =
      'onboarding_downloader_coachmark_seen';
  static const String addTaskCoachmarkKey =
      'onboarding_add_task_coachmark_seen';

  final OnboardingPreferences _preferences;
  final OnboardingEventTracker _eventTracker;

  int _completedVersion = 0;
  OnboardingFinishReason? _finishReason;
  bool _downloaderCoachmarkSeen = false;
  bool _addTaskCoachmarkSeen = false;

  int get completedVersion => _completedVersion;
  OnboardingFinishReason? get finishReason => _finishReason;
  bool get shouldShowOnboarding => _completedVersion < currentVersion;
  bool get shouldShowDownloaderCoachmark => !_downloaderCoachmarkSeen;
  bool get shouldShowAddTaskCoachmark => !_addTaskCoachmarkSeen;

  void _load() {
    _completedVersion = _preferences.readInt(versionKey) ?? 0;
    final storedReason = _preferences.readString(finishReasonKey);
    _finishReason = OnboardingFinishReason.values
        .where((reason) => reason.name == storedReason)
        .firstOrNull;
    _downloaderCoachmarkSeen =
        _preferences.readBool(downloaderCoachmarkKey) ?? false;
    _addTaskCoachmarkSeen = _preferences.readBool(addTaskCoachmarkKey) ?? false;
  }

  Future<void> finish(OnboardingFinishReason reason, {int? step}) async {
    await _preferences.write(versionKey, currentVersion);
    await _preferences.write(finishReasonKey, reason.name);
    _completedVersion = currentVersion;
    _finishReason = reason;
    notifyListeners();
    await _eventTracker(
      reason == OnboardingFinishReason.completed
          ? 'onboarding_completed'
          : 'onboarding_skipped',
      params: <String, Object>{
        'version': currentVersion,
        if (step != null) 'step': step + 1,
      },
    );
  }

  void trackViewed(int step) {
    unawaited(
      _eventTracker(
        'onboarding_viewed',
        params: <String, Object>{'step': step + 1, 'version': currentVersion},
      ),
    );
  }

  void trackNext(int step) {
    unawaited(
      _eventTracker(
        'onboarding_next',
        params: <String, Object>{'step': step + 1, 'version': currentVersion},
      ),
    );
  }

  void trackAddDownloaderClicked() {
    unawaited(
      _eventTracker(
        'onboarding_add_downloader_clicked',
        params: <String, Object>{'version': currentVersion},
      ),
    );
  }

  void trackFirstDownloaderAdded() {
    unawaited(
      _eventTracker(
        'onboarding_first_downloader_added',
        params: <String, Object>{'version': currentVersion},
      ),
    );
  }

  Future<void> markDownloaderCoachmarkSeen() async {
    if (_downloaderCoachmarkSeen) return;
    await _preferences.write(downloaderCoachmarkKey, true);
    _downloaderCoachmarkSeen = true;
    notifyListeners();
  }

  Future<void> markAddTaskCoachmarkSeen() async {
    if (_addTaskCoachmarkSeen) return;
    await _preferences.write(addTaskCoachmarkKey, true);
    _addTaskCoachmarkSeen = true;
    notifyListeners();
  }
}
