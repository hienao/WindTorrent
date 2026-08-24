import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:windwalker/core/utils/log.dart';
import 'package:windwalker/features/monetization/data/ad_entitlement_store.dart';
import 'package:windwalker/features/monetization/data/monetization_gateway.dart';
import 'package:windwalker/features/monetization/domain/monetization_build_config.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';
import 'package:windwalker/services/analytics_service.dart';

enum MonetizationPhase { disabled, idle, initializing, ready }

typedef MonetizationEventTracker =
    Future<void> Function(String name, {Map<String, Object>? params});

class MonetizationController extends ChangeNotifier
    with WidgetsBindingObserver {
  MonetizationController({
    MonetizationBuildConfig? buildConfig,
    MonetizationGateway? gateway,
    AdEntitlementStore? entitlementStore,
    PurchaseVerifier? purchaseVerifier,
    MonetizationEventTracker? eventTracker,
  }) : _buildConfig =
           buildConfig ?? MonetizationBuildConfig.fromBuildEnvironment(),
       _gateway = gateway,
       _entitlementStore = entitlementStore ?? GetStorageAdEntitlementStore(),
       _purchaseVerifier =
           purchaseVerifier ?? const ReceiptPresencePurchaseVerifier(),
       _eventTracker = eventTracker ?? AnalyticsService.instance.track {
    _hasRemovedAds = _entitlementStore.hasRemovedAds;
    _phase = _buildConfig.enabled
        ? MonetizationPhase.idle
        : MonetizationPhase.disabled;
  }

  static const _tag = 'MonetizationController';

  final MonetizationBuildConfig _buildConfig;
  MonetizationGateway? _gateway;
  final AdEntitlementStore _entitlementStore;
  final PurchaseVerifier _purchaseVerifier;
  final MonetizationEventTracker _eventTracker;

  MonetizationPhase _phase = MonetizationPhase.idle;
  StreamSubscription<MonetizationPurchaseUpdate>? _purchaseSubscription;
  MonetizationProduct? _removeAdsProduct;
  bool _remoteAdsEnabled = true;
  bool _consentAllowsAds = false;
  bool _privacyOptionsRequired = false;
  bool _mobileAdsInitialized = false;
  bool _hasRemovedAds = false;
  bool _purchasePending = false;
  bool _restorePending = false;
  bool _debugResetPending = false;
  bool _observingLifecycle = false;
  String? _operationalError;
  String? _purchaseError;
  String? _debugResetError;

  MonetizationPhase get phase => _phase;
  bool get isSupported => _buildConfig.enabled;
  bool get hasRemovedAds => _hasRemovedAds;
  bool get privacyOptionsRequired => _privacyOptionsRequired;
  bool get purchasePending => _purchasePending;
  bool get restorePending => _restorePending;
  bool get debugResetPending => _debugResetPending;
  bool get purchaseAvailable => _removeAdsProduct != null;
  String? get removeAdsPrice => _removeAdsProduct?.price;
  String? get operationalError => _operationalError;
  String? get purchaseError => _purchaseError;
  String? get debugResetError => _debugResetError;
  String get overviewAdUnitId => _buildConfig.overviewAdUnitId;

  MonetizationGateway get _activeGateway =>
      _gateway ??= GoogleMonetizationGateway();

  bool get canShowAds =>
      isSupported &&
      _phase == MonetizationPhase.ready &&
      _remoteAdsEnabled &&
      _consentAllowsAds &&
      _mobileAdsInitialized &&
      !_hasRemovedAds;

  Future<void> initialize() async {
    if (!isSupported || _phase != MonetizationPhase.idle) return;

    _phase = MonetizationPhase.initializing;
    notifyListeners();

    _purchaseSubscription = _activeGateway.purchaseUpdates.listen(
      _handlePurchaseUpdate,
      onError: _handlePurchaseStreamError,
    );

    await _initializePurchases();
    await _initializeAds();

    _phase = MonetizationPhase.ready;
    WidgetsBinding.instance.addObserver(this);
    _observingLifecycle = true;
    notifyListeners();
  }

  Future<void> _initializePurchases() async {
    try {
      _removeAdsProduct = await _activeGateway.initializePurchases(
        _buildConfig.removeAdsProductId,
      );
    } catch (error, stackTrace) {
      _purchaseError = error.toString();
      Log.e('初始化去广告商品失败', error: error, stackTrace: stackTrace, tag: _tag);
    }

    if (_removeAdsProduct != null) {
      try {
        await _reconcileActivePurchases();
      } catch (error, stackTrace) {
        _operationalError = error.toString();
        Log.e(
          '同步去广告权益失败，保留本地权益状态',
          error: error,
          stackTrace: stackTrace,
          tag: _tag,
        );
      }
    }
    notifyListeners();
  }

  Future<void> _initializeAds() async {
    try {
      _remoteAdsEnabled = await _activeGateway.fetchAdsEnabled();
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      Log.e(
        '拉取广告远程开关失败，使用默认开启状态',
        error: error,
        stackTrace: stackTrace,
        tag: _tag,
      );
    }

    if (!_remoteAdsEnabled || _hasRemovedAds) return;

    try {
      await _activeGateway.requestConsentUpdate();
      await _activeGateway.showConsentFormIfRequired();
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      Log.e('更新广告隐私同意失败', error: error, stackTrace: stackTrace, tag: _tag);
    }

    try {
      _consentAllowsAds = await _activeGateway.canRequestAds();
      _privacyOptionsRequired = await _activeGateway.isPrivacyOptionsRequired();
      if (_consentAllowsAds) {
        await _activeGateway.initializeMobileAds();
        _mobileAdsInitialized = true;
        unawaited(_eventTracker('ads_sdk_initialized'));
      }
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      Log.e('初始化广告 SDK 失败', error: error, stackTrace: stackTrace, tag: _tag);
    }
  }

  Future<void> buyRemoveAds() async {
    if (_removeAdsProduct == null || _purchasePending) return;

    _purchaseError = null;
    _purchasePending = true;
    notifyListeners();
    unawaited(_eventTracker('remove_ads_purchase_started'));

    try {
      final started = await _activeGateway.buyRemoveAds();
      if (!started) {
        _purchasePending = false;
        _purchaseError = 'The store did not start the purchase.';
        notifyListeners();
      }
    } catch (error, stackTrace) {
      _purchasePending = false;
      _purchaseError = error.toString();
      notifyListeners();
      Log.e('发起去广告购买失败', error: error, stackTrace: stackTrace, tag: _tag);
    }
  }

  Future<void> restorePurchases() async {
    if (_restorePending) return;

    _purchaseError = null;
    _restorePending = true;
    notifyListeners();
    try {
      await refreshEntitlement();
      unawaited(_eventTracker('remove_ads_restore_requested'));
    } catch (error, stackTrace) {
      _purchaseError = error.toString();
      Log.e('恢复去广告购买失败', error: error, stackTrace: stackTrace, tag: _tag);
    } finally {
      _restorePending = false;
      notifyListeners();
    }
  }

  Future<void> refreshEntitlement() async {
    if (!isSupported || _removeAdsProduct == null) return;

    final hadRemovedAds = _hasRemovedAds;
    await _reconcileActivePurchases();
    if (hadRemovedAds && !_hasRemovedAds) {
      await _initializeAds();
    }
  }

  Future<bool> debugResetRemoveAdsPurchase() async {
    if (!kDebugMode) {
      throw UnsupportedError(
        'Remove-ads purchase reset is only available in Debug builds.',
      );
    }
    if (!isSupported || _debugResetPending) return false;

    _debugResetError = null;
    _debugResetPending = true;
    notifyListeners();

    try {
      final purchases = await _activeGateway.queryActivePurchases();
      final activeRemoveAdsPurchases = purchases.where(
        (purchase) =>
            purchase.productId == _buildConfig.removeAdsProductId &&
            (purchase.status == MonetizationPurchaseStatus.purchased ||
                purchase.status == MonetizationPurchaseStatus.restored),
      );
      for (final purchase in activeRemoveAdsPurchases) {
        await _activeGateway.consumePurchase(purchase);
      }

      final hadRemovedAds = _hasRemovedAds;
      await _entitlementStore.setHasRemovedAds(false);
      _hasRemovedAds = false;
      if (hadRemovedAds) {
        await _initializeAds();
      }
      unawaited(_eventTracker('debug_remove_ads_purchase_reset'));
      return true;
    } catch (error, stackTrace) {
      _debugResetError = error.toString();
      Log.e('Debug 重置去广告购买失败', error: error, stackTrace: stackTrace, tag: _tag);
      return false;
    } finally {
      _debugResetPending = false;
      notifyListeners();
    }
  }

  Future<void> _reconcileActivePurchases() async {
    final purchases = await _activeGateway.queryActivePurchases();
    final entitledPurchases = purchases
        .where(
          (purchase) =>
              purchase.productId == _buildConfig.removeAdsProductId &&
              (purchase.status == MonetizationPurchaseStatus.purchased ||
                  purchase.status == MonetizationPurchaseStatus.restored),
        )
        .toList(growable: false);

    if (entitledPurchases.isEmpty) {
      if (_hasRemovedAds) {
        await _entitlementStore.setHasRemovedAds(false);
        _hasRemovedAds = false;
        notifyListeners();
      }
      return;
    }

    final purchase = entitledPurchases.single;
    if (!await _purchaseVerifier.verify(purchase)) {
      throw StateError('Active purchase receipt verification failed.');
    }

    if (!_hasRemovedAds) {
      await _entitlementStore.setHasRemovedAds(true);
      _hasRemovedAds = true;
    }
    await _activeGateway.completePurchase(purchase);
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _phase == MonetizationPhase.ready) {
      unawaited(_refreshEntitlementAfterResume());
    }
  }

  Future<void> _refreshEntitlementAfterResume() async {
    try {
      await refreshEntitlement();
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      notifyListeners();
      Log.e(
        'App 回到前台时同步去广告权益失败，保留本地权益状态',
        error: error,
        stackTrace: stackTrace,
        tag: _tag,
      );
    }
  }

  Future<void> showPrivacyOptions() async {
    try {
      await _activeGateway.showPrivacyOptions();
      _consentAllowsAds = await _activeGateway.canRequestAds();
      _privacyOptionsRequired = await _activeGateway.isPrivacyOptionsRequired();
      if (_consentAllowsAds && !_mobileAdsInitialized && !_hasRemovedAds) {
        await _activeGateway.initializeMobileAds();
        _mobileAdsInitialized = true;
      }
      notifyListeners();
    } catch (error, stackTrace) {
      _operationalError = error.toString();
      notifyListeners();
      Log.e('打开广告隐私选项失败', error: error, stackTrace: stackTrace, tag: _tag);
      rethrow;
    }
  }

  Future<void> _handlePurchaseUpdate(
    MonetizationPurchaseUpdate purchase,
  ) async {
    final isCurrentProduct =
        purchase.productId == _buildConfig.removeAdsProductId;
    final isProductlessTerminalUpdate =
        _purchasePending &&
        purchase.productId.isEmpty &&
        (purchase.status == MonetizationPurchaseStatus.canceled ||
            purchase.status == MonetizationPurchaseStatus.error);
    if (!isCurrentProduct && !isProductlessTerminalUpdate) return;

    switch (purchase.status) {
      case MonetizationPurchaseStatus.pending:
        _purchasePending = true;
        _purchaseError = null;
      case MonetizationPurchaseStatus.purchased:
      case MonetizationPurchaseStatus.restored:
        try {
          final verified = await _purchaseVerifier.verify(purchase);
          if (!verified) {
            _purchasePending = false;
            _purchaseError = 'Purchase receipt verification failed.';
            notifyListeners();
            return;
          }
          await _entitlementStore.setHasRemovedAds(true);
          _hasRemovedAds = true;
          _purchasePending = false;
          _purchaseError = null;
          await _activeGateway.completePurchase(purchase);
          unawaited(
            _eventTracker(
              purchase.status == MonetizationPurchaseStatus.restored
                  ? 'remove_ads_purchase_restored'
                  : 'remove_ads_purchase_completed',
            ),
          );
        } catch (error, stackTrace) {
          _purchasePending = false;
          _purchaseError = error.toString();
          Log.e('交付去广告权益失败', error: error, stackTrace: stackTrace, tag: _tag);
        }
      case MonetizationPurchaseStatus.error:
        _purchasePending = false;
        _purchaseError = purchase.errorMessage ?? 'Purchase failed.';
        unawaited(_eventTracker('remove_ads_purchase_failed'));
      case MonetizationPurchaseStatus.canceled:
        _purchasePending = false;
        _purchaseError = null;
    }
    notifyListeners();
  }

  void _handlePurchaseStreamError(Object error, StackTrace stackTrace) {
    _purchasePending = false;
    _purchaseError = error.toString();
    notifyListeners();
    Log.e('购买状态流异常', error: error, stackTrace: stackTrace, tag: _tag);
  }

  @override
  void dispose() {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _purchaseSubscription?.cancel();
    final gateway = _gateway;
    if (gateway != null) {
      unawaited(gateway.dispose());
    }
    super.dispose();
  }
}
