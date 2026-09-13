import 'package:windwalker/features/advertising/data/platform_advertising_service.dart';
import 'package:windwalker/features/advertising/data/remote_advertising_config_service.dart';
import 'package:windwalker/features/advertising/domain/advertising_models.dart';

Future<void> ignoreAdvertisingEvent(
  String name, {
  Map<String, Object>? params,
}) async {}

class FakeAdvertisingConfigService implements AdvertisingConfigService {
  bool adsEnabled = true;
  int fetchCalls = 0;

  @override
  Future<bool> fetchAdsEnabled() async {
    fetchCalls++;
    return adsEnabled;
  }
}

class FakeAdvertisingPlatformService implements AdvertisingPlatformService {
  AdvertisingConsentState state = const AdvertisingConsentState(
    canRequestAds: true,
    privacyOptionsRequired: true,
    sdkInitialized: true,
  );
  double resolvedBannerHeight = 72;
  int prepareCalls = 0;
  int privacyOptionsCalls = 0;
  int bannerHeightCalls = 0;

  @override
  Future<AdvertisingConsentState> prepare() async {
    prepareCalls++;
    return state;
  }

  @override
  Future<AdvertisingConsentState> showPrivacyOptions() async {
    privacyOptionsCalls++;
    return state;
  }

  @override
  Future<double> bannerHeight(double width) async {
    bannerHeightCalls++;
    return resolvedBannerHeight;
  }
}
