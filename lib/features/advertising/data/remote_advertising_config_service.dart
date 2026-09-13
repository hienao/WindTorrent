import 'package:firebase_remote_config/firebase_remote_config.dart';

abstract interface class AdvertisingConfigService {
  Future<bool> fetchAdsEnabled();
}

class FirebaseAdvertisingConfigService implements AdvertisingConfigService {
  FirebaseAdvertisingConfigService({FirebaseRemoteConfig? remoteConfig})
    : _remoteConfig = remoteConfig ?? FirebaseRemoteConfig.instance;

  static const adsEnabledKey = 'ads_enabled';

  final FirebaseRemoteConfig _remoteConfig;

  @override
  Future<bool> fetchAdsEnabled() async {
    await _remoteConfig.setDefaults(const <String, Object>{
      adsEnabledKey: true,
    });
    await _remoteConfig.ensureInitialized();
    await _remoteConfig.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: const Duration(hours: 1),
      ),
    );
    await _remoteConfig.fetchAndActivate();
    return _remoteConfig.getBool(adsEnabledKey);
  }
}
