import 'package:get_storage/get_storage.dart';

abstract interface class AdEntitlementStore {
  bool get hasRemovedAds;

  Future<void> setHasRemovedAds(bool value);
}

class GetStorageAdEntitlementStore implements AdEntitlementStore {
  GetStorageAdEntitlementStore({GetStorage? storage})
    : _storage = storage ?? GetStorage();

  static const _key = 'monetization_remove_ads_entitlement';

  final GetStorage _storage;

  @override
  bool get hasRemovedAds => _storage.read<bool>(_key) ?? false;

  @override
  Future<void> setHasRemovedAds(bool value) => _storage.write(_key, value);
}
