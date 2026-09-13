import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:windwalker/core/edition/app_edition.dart';
import 'package:windwalker/core/utils/log.dart';
import 'package:windwalker/features/advertising/data/platform_advertising_service.dart';
import 'package:windwalker/features/advertising/data/remote_advertising_config_service.dart';
import 'package:windwalker/features/advertising/domain/advertising_models.dart';
import 'package:windwalker/services/analytics_service.dart';

typedef AdvertisingEventTracker =
    Future<void> Function(String name, {Map<String, Object>? params});

class AdvertisingController extends ChangeNotifier with WidgetsBindingObserver {
  AdvertisingController({
    AppEdition? edition,
    bool? platformSupported,
    AdvertisingConfigService? configService,
    AdvertisingPlatformService? platformService,
    AdvertisingEventTracker? eventTracker,
    DateTime Function()? clock,
    DateTime? installTime,
  }) : _edition = edition ?? AppEdition.current,
       _platformSupported =
           platformSupported ?? defaultTargetPlatform == TargetPlatform.android,
       _configService = configService,
       _platformService = platformService,
       _eventTracker = eventTracker ?? AnalyticsService.instance.track,
       _clock = clock ?? DateTime.now,
       _installTime = installTime?.toUtc() {
    _phase = isSupported ? AdvertisingPhase.idle : AdvertisingPhase.disabled;
  }

  static const _tag = 'AdvertisingController';
  static const adFreeInstallPeriod = Duration(days: 7);

  final AppEdition _edition;
  final bool _platformSupported;
  AdvertisingConfigService? _configService;
  AdvertisingPlatformService? _platformService;
  final AdvertisingEventTracker _eventTracker;
  final DateTime Function() _clock;
  final DateTime? _installTime;

  AdvertisingPhase _phase = AdvertisingPhase.idle;
  bool _remoteAdsEnabled = true;
  bool _consentAllowsAds = false;
  bool _privacyOptionsRequired = false;
  bool _mobileAdsInitialized = false;
  bool _adSetupAttempted = false;
  bool _observingLifecycle = false;
  String? _operationalError;

  AdvertisingPhase get phase => _phase;
  bool get isSupported => _platformSupported && _edition.isFree;
  bool get privacyOptionsRequired => _privacyOptionsRequired;
  String? get operationalError => _operationalError;

  bool get isInAdFreeInstallPeriod {
    final installTime = _installTime;
    if (installTime == null) return false;
    return _clock().toUtc().difference(installTime) < adFreeInstallPeriod;
  }

  DateTime? get adFreeInstallPeriodEndsAt =>
      _installTime?.add(adFreeInstallPeriod);

  bool get canShowAds =>
      isSupported &&
      _phase == AdvertisingPhase.ready &&
      _remoteAdsEnabled &&
      _consentAllowsAds &&
      _mobileAdsInitialized &&
      !isInAdFreeInstallPeriod;

  AdvertisingConfigService get _activeConfigService =>
      _configService ??= FirebaseAdvertisingConfigService();

  AdvertisingPlatformService get _activePlatformService =>
      _platformService ??= const MethodChannelAdvertisingPlatformService();

  Future<void> initialize() async {
    if (!isSupported || _phase != AdvertisingPhase.idle) return;

    _phase = AdvertisingPhase.initializing;
    notifyListeners();
    if (!_observingLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }

    await _initializeAds();
    _phase = AdvertisingPhase.ready;
    notifyListeners();
  }

  Future<void> _initializeAds() async {
    if (isInAdFreeInstallPeriod || _adSetupAttempted) return;
    _adSetupAttempted = true;

    try {
      _remoteAdsEnabled = await _activeConfigService.fetchAdsEnabled();
      if (!_remoteAdsEnabled) return;

      _applyConsentState(await _activePlatformService.prepare());
      if (_mobileAdsInitialized) {
        unawaited(_eventTracker('ads_sdk_initialized'));
      }
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      Log.e('初始化广告失败', error: error, stackTrace: stackTrace, tag: _tag);
    }
  }

  Future<void> showPrivacyOptions() async {
    if (!isSupported) return;
    try {
      _applyConsentState(await _activePlatformService.showPrivacyOptions());
      _operationalError = null;
      notifyListeners();
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      notifyListeners();
      Log.e('打开广告隐私选项失败', error: error, stackTrace: stackTrace, tag: _tag);
      rethrow;
    }
  }

  Future<double> bannerHeight(double width) {
    if (!canShowAds) {
      throw StateError('Banner size requested while advertising is disabled.');
    }
    return _activePlatformService.bannerHeight(width);
  }

  void _applyConsentState(AdvertisingConsentState state) {
    _consentAllowsAds = state.canRequestAds;
    _privacyOptionsRequired = state.privacyOptionsRequired;
    _mobileAdsInitialized = state.sdkInitialized;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        _phase != AdvertisingPhase.ready ||
        _adSetupAttempted ||
        isInAdFreeInstallPeriod) {
      return;
    }
    unawaited(_initializeAds().then((_) => notifyListeners()));
  }

  @override
  void dispose() {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}
