import 'package:get_storage/get_storage.dart';

/// Persistence boundary for onboarding progress.
abstract interface class OnboardingPreferences {
  int? readInt(String key);

  String? readString(String key);

  bool? readBool(String key);

  Future<void> write(String key, Object value);
}

class GetStorageOnboardingPreferences implements OnboardingPreferences {
  GetStorageOnboardingPreferences({GetStorage? storage})
    : _storage = storage ?? GetStorage();

  final GetStorage _storage;

  @override
  int? readInt(String key) => _storage.read<int>(key);

  @override
  String? readString(String key) => _storage.read<String>(key);

  @override
  bool? readBool(String key) => _storage.read<bool>(key);

  @override
  Future<void> write(String key, Object value) => _storage.write(key, value);
}
