import 'package:windwalker/features/onboarding/data/onboarding_preferences.dart';

class MemoryOnboardingPreferences implements OnboardingPreferences {
  MemoryOnboardingPreferences([Map<String, Object>? values])
    : values = <String, Object>{...?values};

  final Map<String, Object> values;

  @override
  bool? readBool(String key) => values[key] as bool?;

  @override
  int? readInt(String key) => values[key] as int?;

  @override
  String? readString(String key) => values[key] as String?;

  @override
  Future<void> write(String key, Object value) async {
    values[key] = value;
  }
}

class RecordedOnboardingEvent {
  const RecordedOnboardingEvent(this.name, this.params);

  final String name;
  final Map<String, Object>? params;
}

class OnboardingEventRecorder {
  final List<RecordedOnboardingEvent> events = [];

  Future<void> track(String name, {Map<String, Object>? params}) async {
    events.add(RecordedOnboardingEvent(name, params));
  }
}
