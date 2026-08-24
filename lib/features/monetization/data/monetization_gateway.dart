import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';

abstract interface class MonetizationGateway {
  Stream<MonetizationPurchaseUpdate> get purchaseUpdates;

  Future<bool> fetchAdsEnabled();

  Future<void> requestConsentUpdate();

  Future<void> showConsentFormIfRequired();

  Future<bool> canRequestAds();

  Future<bool> isPrivacyOptionsRequired();

  Future<void> showPrivacyOptions();

  Future<void> initializeMobileAds();

  Future<MonetizationProduct?> initializePurchases(String productId);

  Future<List<MonetizationPurchaseUpdate>> queryActivePurchases();

  Future<bool> buyRemoveAds();

  Future<void> completePurchase(MonetizationPurchaseUpdate purchase);

  Future<void> consumePurchase(MonetizationPurchaseUpdate purchase);

  Future<void> dispose();
}

class GoogleMonetizationGateway implements MonetizationGateway {
  GoogleMonetizationGateway({
    FirebaseRemoteConfig? remoteConfig,
    InAppPurchase? inAppPurchase,
  }) : _remoteConfig = remoteConfig ?? FirebaseRemoteConfig.instance,
       _inAppPurchase = inAppPurchase ?? InAppPurchase.instance;

  static const adsEnabledKey = 'ads_enabled';

  final FirebaseRemoteConfig _remoteConfig;
  final InAppPurchase _inAppPurchase;
  final StreamController<MonetizationPurchaseUpdate> _purchaseController =
      StreamController<MonetizationPurchaseUpdate>.broadcast();

  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  ProductDetails? _removeAdsProduct;
  bool _mobileAdsInitialized = false;

  @override
  Stream<MonetizationPurchaseUpdate> get purchaseUpdates =>
      _purchaseController.stream;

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

  @override
  Future<void> requestConsentUpdate() {
    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      completer.complete,
      (error) => completer.completeError(
        StateError('UMP ${error.errorCode}: ${error.message}'),
      ),
    );
    return completer.future;
  }

  @override
  Future<void> showConsentFormIfRequired() async {
    await ConsentForm.loadAndShowConsentFormIfRequired((error) {
      if (error != null) {
        throw StateError('UMP ${error.errorCode}: ${error.message}');
      }
    });
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> isPrivacyOptionsRequired() async {
    return await ConsentInformation.instance
            .getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;
  }

  @override
  Future<void> showPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((error) {
      if (error != null) {
        throw StateError('UMP ${error.errorCode}: ${error.message}');
      }
    });
  }

  @override
  Future<void> initializeMobileAds() async {
    if (_mobileAdsInitialized) return;
    await MobileAds.instance.initialize();
    _mobileAdsInitialized = true;
  }

  @override
  Future<MonetizationProduct?> initializePurchases(String productId) async {
    _purchaseSubscription ??= _inAppPurchase.purchaseStream.listen(
      _handlePurchaseDetails,
      onError: _purchaseController.addError,
    );

    if (!await _inAppPurchase.isAvailable()) return null;

    final response = await _inAppPurchase.queryProductDetails({productId});
    if (response.error != null) {
      throw StateError(response.error.toString());
    }
    if (response.notFoundIDs.contains(productId)) return null;

    _removeAdsProduct = response.productDetails.singleWhere(
      (product) => product.id == productId,
    );
    return MonetizationProduct(
      id: _removeAdsProduct!.id,
      price: _removeAdsProduct!.price,
    );
  }

  @override
  Future<List<MonetizationPurchaseUpdate>> queryActivePurchases() async {
    final addition = _inAppPurchase
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final response = await addition.queryPastPurchases();
    final error = response.error;
    if (error != null) {
      throw StateError(
        'Google Play purchase query failed: ${error.code}: ${error.message}',
      );
    }
    return response.pastPurchases
        .map(_toPurchaseUpdate)
        .toList(growable: false);
  }

  @override
  Future<bool> buyRemoveAds() async {
    final product = _removeAdsProduct;
    if (product == null) {
      throw StateError('Remove-ads product is unavailable.');
    }
    return _inAppPurchase.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  @override
  Future<void> completePurchase(MonetizationPurchaseUpdate purchase) async {
    final details = purchase.source as PurchaseDetails;
    if (details.pendingCompletePurchase) {
      await _inAppPurchase.completePurchase(details);
    }
  }

  @override
  Future<void> consumePurchase(MonetizationPurchaseUpdate purchase) async {
    final details = purchase.source as PurchaseDetails;
    final addition = _inAppPurchase
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final result = await addition.consumePurchase(details);
    if (result.responseCode != BillingResponse.ok) {
      throw StateError(
        'Google Play purchase consumption failed: '
        '${result.responseCode.name}: ${result.debugMessage}',
      );
    }
  }

  void _handlePurchaseDetails(List<PurchaseDetails> detailsList) {
    for (final details in detailsList) {
      _purchaseController.add(_toPurchaseUpdate(details));
    }
  }

  MonetizationPurchaseUpdate _toPurchaseUpdate(PurchaseDetails details) {
    return MonetizationPurchaseUpdate(
      productId: details.productID,
      status: switch (details.status) {
        PurchaseStatus.pending => MonetizationPurchaseStatus.pending,
        PurchaseStatus.purchased => MonetizationPurchaseStatus.purchased,
        PurchaseStatus.restored => MonetizationPurchaseStatus.restored,
        PurchaseStatus.error => MonetizationPurchaseStatus.error,
        PurchaseStatus.canceled => MonetizationPurchaseStatus.canceled,
      },
      verificationData: details.verificationData.serverVerificationData,
      pendingCompletePurchase: details.pendingCompletePurchase,
      source: details,
      errorMessage: details.error?.message,
    );
  }

  @override
  Future<void> dispose() async {
    await _purchaseSubscription?.cancel();
    await _purchaseController.close();
  }
}
