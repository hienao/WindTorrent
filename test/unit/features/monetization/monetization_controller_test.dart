import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/features/monetization/domain/monetization_build_config.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';
import 'package:windwalker/features/monetization/presentation/controllers/monetization_controller.dart';

import '../../../helpers/fake_monetization.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const enabledConfig = MonetizationBuildConfig(
    enabled: true,
    overviewAdUnitId: 'test-overview',
    removeAdsProductId: 'remove_ads',
  );

  test('non-Play channel stays disabled without touching gateway', () async {
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: const MonetizationBuildConfig(
        enabled: false,
        overviewAdUnitId: '',
        removeAdsProductId: 'remove_ads',
      ),
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.phase, MonetizationPhase.disabled);
    expect(controller.canShowAds, isFalse);
    expect(gateway.consentUpdateCalls, 0);
    expect(gateway.mobileAdsInitializeCalls, 0);
  });

  test('eligible Play user initializes consent, ads, and product', () async {
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.phase, MonetizationPhase.ready);
    expect(controller.canShowAds, isTrue);
    expect(controller.purchaseAvailable, isTrue);
    expect(controller.removeAdsPrice, r'$2.99');
    expect(controller.privacyOptionsRequired, isTrue);
    expect(gateway.consentUpdateCalls, 1);
    expect(gateway.mobileAdsInitializeCalls, 1);
  });

  test('remote kill switch prevents consent and ad initialization', () async {
    final gateway = FakeMonetizationGateway()..adsEnabled = false;
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.canShowAds, isFalse);
    expect(gateway.consentUpdateCalls, 0);
    expect(gateway.mobileAdsInitializeCalls, 0);
  });

  test(
    'successful empty active-purchase query revokes cached entitlement',
    () async {
      final gateway = FakeMonetizationGateway();
      final store = MemoryAdEntitlementStore(hasRemovedAds: true);
      final controller = MonetizationController(
        buildConfig: enabledConfig,
        gateway: gateway,
        entitlementStore: store,
        eventTracker: ignoreMonetizationEvent,
      );
      addTearDown(controller.dispose);

      await controller.initialize();

      expect(controller.hasRemovedAds, isFalse);
      expect(store.hasRemovedAds, isFalse);
      expect(controller.canShowAds, isTrue);
      expect(gateway.activePurchaseQueryCalls, 1);
      expect(gateway.consentUpdateCalls, 1);
      expect(gateway.mobileAdsInitializeCalls, 1);
    },
  );

  test('active purchase preserves cached entitlement', () async {
    final gateway = FakeMonetizationGateway()
      ..activePurchases = const [
        MonetizationPurchaseUpdate(
          productId: 'remove_ads',
          status: MonetizationPurchaseStatus.purchased,
          verificationData: 'signed-receipt',
          pendingCompletePurchase: false,
          source: 'active-purchase',
        ),
      ];
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(hasRemovedAds: true),
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.hasRemovedAds, isTrue);
    expect(controller.canShowAds, isFalse);
    expect(gateway.consentUpdateCalls, 0);
    expect(gateway.completeCalls, 1);
  });

  test('active-purchase query failure retains cached entitlement', () async {
    final gateway = FakeMonetizationGateway()
      ..activePurchaseQueryError = StateError('Play unavailable');
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.hasRemovedAds, isTrue);
    expect(store.hasRemovedAds, isTrue);
    expect(controller.canShowAds, isFalse);
    expect(controller.operationalError, contains('Play unavailable'));
    expect(gateway.consentUpdateCalls, 0);
  });

  test(
    'manual restore reconciles a refunded purchase and initializes ads',
    () async {
      final gateway = FakeMonetizationGateway()
        ..activePurchases = const [
          MonetizationPurchaseUpdate(
            productId: 'remove_ads',
            status: MonetizationPurchaseStatus.purchased,
            verificationData: 'signed-receipt',
            pendingCompletePurchase: false,
            source: 'active-purchase',
          ),
        ];
      final store = MemoryAdEntitlementStore(hasRemovedAds: true);
      final controller = MonetizationController(
        buildConfig: enabledConfig,
        gateway: gateway,
        entitlementStore: store,
        eventTracker: ignoreMonetizationEvent,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      gateway.activePurchases = const [];
      await controller.restorePurchases();

      expect(controller.hasRemovedAds, isFalse);
      expect(store.hasRemovedAds, isFalse);
      expect(controller.canShowAds, isTrue);
      expect(gateway.activePurchaseQueryCalls, 2);
      expect(gateway.consentUpdateCalls, 1);
      expect(gateway.mobileAdsInitializeCalls, 1);
    },
  );

  test('resuming the app reconciles a refunded purchase', () async {
    final gateway = FakeMonetizationGateway()
      ..activePurchases = const [
        MonetizationPurchaseUpdate(
          productId: 'remove_ads',
          status: MonetizationPurchaseStatus.purchased,
          verificationData: 'signed-receipt',
          pendingCompletePurchase: false,
          source: 'active-purchase',
        ),
      ];
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    gateway.activePurchases = const [];
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.hasRemovedAds, isFalse);
    expect(store.hasRemovedAds, isFalse);
    expect(gateway.activePurchaseQueryCalls, 2);
    expect(gateway.mobileAdsInitializeCalls, 1);
  });

  test('Debug reset consumes the active purchase and revokes access', () async {
    const purchase = MonetizationPurchaseUpdate(
      productId: 'remove_ads',
      status: MonetizationPurchaseStatus.purchased,
      verificationData: 'signed-receipt',
      pendingCompletePurchase: false,
      source: 'active-purchase',
    );
    final gateway = FakeMonetizationGateway()
      ..activePurchases = const [purchase];
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final succeeded = await controller.debugResetRemoveAdsPurchase();

    expect(succeeded, isTrue);
    expect(controller.hasRemovedAds, isFalse);
    expect(store.hasRemovedAds, isFalse);
    expect(controller.canShowAds, isTrue);
    expect(controller.debugResetError, isNull);
    expect(gateway.consumeCalls, 1);
    expect(gateway.activePurchases, isEmpty);
  });

  test('Debug reset failure retains the existing entitlement', () async {
    const purchase = MonetizationPurchaseUpdate(
      productId: 'remove_ads',
      status: MonetizationPurchaseStatus.purchased,
      verificationData: 'signed-receipt',
      pendingCompletePurchase: false,
      source: 'active-purchase',
    );
    final gateway = FakeMonetizationGateway()
      ..activePurchases = const [purchase]
      ..consumeError = StateError('consume failed');
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final succeeded = await controller.debugResetRemoveAdsPurchase();

    expect(succeeded, isFalse);
    expect(controller.hasRemovedAds, isTrue);
    expect(store.hasRemovedAds, isTrue);
    expect(controller.debugResetError, contains('consume failed'));
    expect(gateway.consumeCalls, 1);
  });

  test(
    'verified purchase persists entitlement and completes transaction',
    () async {
      final gateway = FakeMonetizationGateway();
      final store = MemoryAdEntitlementStore();
      final controller = MonetizationController(
        buildConfig: enabledConfig,
        gateway: gateway,
        entitlementStore: store,
        eventTracker: ignoreMonetizationEvent,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      gateway.emitPurchase(
        const MonetizationPurchaseUpdate(
          productId: 'remove_ads',
          status: MonetizationPurchaseStatus.purchased,
          verificationData: 'signed-receipt',
          pendingCompletePurchase: true,
          source: 'fake-purchase',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(controller.hasRemovedAds, isTrue);
      expect(store.hasRemovedAds, isTrue);
      expect(controller.canShowAds, isFalse);
      expect(gateway.completeCalls, 1);
    },
  );

  test('missing receipt does not deliver entitlement', () async {
    final gateway = FakeMonetizationGateway();
    final store = MemoryAdEntitlementStore();
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    gateway.emitPurchase(
      const MonetizationPurchaseUpdate(
        productId: 'remove_ads',
        status: MonetizationPurchaseStatus.purchased,
        verificationData: '',
        pendingCompletePurchase: true,
        source: 'fake-purchase',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.hasRemovedAds, isFalse);
    expect(controller.purchaseError, isNotNull);
    expect(gateway.completeCalls, 0);
  });

  test('productless cancellation clears pending purchase for retry', () async {
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.buyRemoveAds();
    expect(controller.purchasePending, isTrue);
    expect(gateway.purchaseCalls, 1);

    gateway.emitPurchase(
      const MonetizationPurchaseUpdate(
        productId: '',
        status: MonetizationPurchaseStatus.canceled,
        verificationData: '',
        pendingCompletePurchase: false,
        source: 'fake-cancellation',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.purchasePending, isFalse);
    expect(controller.purchaseError, isNull);

    await controller.buyRemoveAds();
    expect(controller.purchasePending, isTrue);
    expect(gateway.purchaseCalls, 2);
  });
}
