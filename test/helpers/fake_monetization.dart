import 'dart:async';

import 'package:windwalker/features/monetization/data/ad_entitlement_store.dart';
import 'package:windwalker/features/monetization/data/monetization_gateway.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';

Future<void> ignoreMonetizationEvent(
  String name, {
  Map<String, Object>? params,
}) async {}

class MemoryAdEntitlementStore implements AdEntitlementStore {
  MemoryAdEntitlementStore({
    bool hasRemovedAds = false,
    DateTime? lastVerificationAttemptAt,
  }) : _hasRemovedAds = hasRemovedAds,
       _lastVerificationAttemptAt = lastVerificationAttemptAt;

  bool _hasRemovedAds;
  DateTime? _lastVerificationAttemptAt;

  @override
  bool get hasRemovedAds => _hasRemovedAds;

  @override
  DateTime? get lastVerificationAttemptAt => _lastVerificationAttemptAt;

  @override
  Future<void> setHasRemovedAds(bool value) async {
    _hasRemovedAds = value;
  }

  @override
  Future<void> setLastVerificationAttemptAt(DateTime value) async {
    _lastVerificationAttemptAt = value;
  }
}

class FakePurchaseVerifier implements PurchaseVerifier {
  FakePurchaseVerifier({
    PurchaseVerificationResult result = const PurchaseVerificationResult(
      state: PurchaseVerificationState.active,
      reason: 'test_active',
    ),
  }) : _result = result;

  PurchaseVerificationResult _result;
  int calls = 0;

  set result(PurchaseVerificationResult value) => _result = value;

  @override
  Future<PurchaseVerificationResult> verify(
    MonetizationPurchaseUpdate purchase,
  ) async {
    calls++;
    return _result;
  }
}

class FakeMonetizationGateway implements MonetizationGateway {
  final StreamController<MonetizationPurchaseUpdate> _purchases =
      StreamController<MonetizationPurchaseUpdate>.broadcast();

  bool adsEnabled = true;
  bool consentAllowsAds = true;
  bool privacyOptionsRequired = true;
  MonetizationProduct? product = const MonetizationProduct(
    id: 'remove_ads',
    price: r'$2.99',
  );
  List<MonetizationPurchaseUpdate> activePurchases = const [];
  Object? activePurchaseQueryError;
  int consentUpdateCalls = 0;
  int mobileAdsInitializeCalls = 0;
  int purchaseCalls = 0;
  int activePurchaseQueryCalls = 0;
  int completeCalls = 0;
  int privacyOptionsCalls = 0;

  @override
  Stream<MonetizationPurchaseUpdate> get purchaseUpdates => _purchases.stream;

  void emitPurchase(MonetizationPurchaseUpdate purchase) {
    _purchases.add(purchase);
  }

  @override
  Future<bool> fetchAdsEnabled() async => adsEnabled;

  @override
  Future<void> requestConsentUpdate() async {
    consentUpdateCalls++;
  }

  @override
  Future<void> showConsentFormIfRequired() async {}

  @override
  Future<bool> canRequestAds() async => consentAllowsAds;

  @override
  Future<bool> isPrivacyOptionsRequired() async => privacyOptionsRequired;

  @override
  Future<void> showPrivacyOptions() async {
    privacyOptionsCalls++;
  }

  @override
  Future<void> initializeMobileAds() async {
    mobileAdsInitializeCalls++;
  }

  @override
  Future<MonetizationProduct?> initializePurchases(String productId) async =>
      product;

  @override
  Future<List<MonetizationPurchaseUpdate>> queryActivePurchases() async {
    activePurchaseQueryCalls++;
    final error = activePurchaseQueryError;
    if (error != null) throw error;
    return activePurchases;
  }

  @override
  Future<bool> buyRemoveAds() async {
    purchaseCalls++;
    return true;
  }

  @override
  Future<void> completePurchase(MonetizationPurchaseUpdate purchase) async {
    completeCalls++;
  }

  @override
  Future<void> dispose() async {
    await _purchases.close();
  }
}
