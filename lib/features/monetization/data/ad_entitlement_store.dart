import 'package:get_storage/get_storage.dart';

abstract interface class AdEntitlementStore {
  bool get hasRemovedAds;
  DateTime? get lastVerificationAttemptAt;

  Future<void> setHasRemovedAds(bool value);
  Future<void> setLastVerificationAttemptAt(DateTime value);
}

class GetStorageAdEntitlementStore implements AdEntitlementStore {
  GetStorageAdEntitlementStore({GetStorage? storage})
    : _storage = storage ?? GetStorage();

  static const _entitlementKey = 'monetization_remove_ads_entitlement';
  static const _lastVerificationAttemptKey =
      'monetization_last_verification_attempt_at';

  final GetStorage _storage;

  @override
  bool get hasRemovedAds => _storage.read<bool>(_entitlementKey) ?? false;

  @override
  DateTime? get lastVerificationAttemptAt {
    final milliseconds = _storage.read<int>(_lastVerificationAttemptKey);
    return milliseconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  }

  @override
  Future<void> setHasRemovedAds(bool value) =>
      _storage.write(_entitlementKey, value);

  @override
  Future<void> setLastVerificationAttemptAt(DateTime value) => _storage.write(
    _lastVerificationAttemptKey,
    value.toUtc().millisecondsSinceEpoch,
  );
}
