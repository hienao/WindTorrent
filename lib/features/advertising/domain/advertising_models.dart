enum AdvertisingPhase { disabled, idle, initializing, ready }

class AdvertisingConsentState {
  const AdvertisingConsentState({
    required this.canRequestAds,
    required this.privacyOptionsRequired,
    required this.sdkInitialized,
  });

  factory AdvertisingConsentState.fromMap(Map<Object?, Object?> value) {
    return AdvertisingConsentState(
      canRequestAds: value['canRequestAds'] == true,
      privacyOptionsRequired: value['privacyOptionsRequired'] == true,
      sdkInitialized: value['sdkInitialized'] == true,
    );
  }

  static const unavailable = AdvertisingConsentState(
    canRequestAds: false,
    privacyOptionsRequired: false,
    sdkInitialized: false,
  );

  final bool canRequestAds;
  final bool privacyOptionsRequired;
  final bool sdkInitialized;
}
