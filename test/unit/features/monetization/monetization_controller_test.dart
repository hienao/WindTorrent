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

  test('new install stays ad-free for the first seven days', () async {
    var now = DateTime.utc(2026, 8, 7, 23, 59);
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
      clock: () => now,
      installTime: DateTime.utc(2026, 8, 1),
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.phase, MonetizationPhase.ready);
    expect(controller.purchaseAvailable, isTrue);
    expect(controller.isInAdFreeInstallPeriod, isTrue);
    expect(controller.canShowAds, isFalse);
    expect(controller.adFreeInstallPeriodEndsAt, DateTime.utc(2026, 8, 8));
    expect(gateway.consentUpdateCalls, 0);
    expect(gateway.mobileAdsInitializeCalls, 0);

    now = DateTime.utc(2026, 8, 8);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.isInAdFreeInstallPeriod, isFalse);
    expect(controller.canShowAds, isTrue);
    expect(gateway.consentUpdateCalls, 1);
    expect(gateway.mobileAdsInitializeCalls, 1);
  });

  test('install exactly seven days old initializes ads normally', () async {
    final now = DateTime.utc(2026, 8, 8);
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
      clock: () => now,
      installTime: DateTime.utc(2026, 8, 1),
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.isInAdFreeInstallPeriod, isFalse);
    expect(controller.canShowAds, isTrue);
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

  test('server inactive result removes cached entitlement', () async {
    final gateway = FakeMonetizationGateway()
      ..activePurchases = const [
        MonetizationPurchaseUpdate(
          productId: 'remove_ads',
          status: MonetizationPurchaseStatus.purchased,
          verificationData: 'revoked-token',
          pendingCompletePurchase: false,
          source: 'active-purchase',
        ),
      ];
    final verifier = FakePurchaseVerifier(
      result: const PurchaseVerificationResult(
        state: PurchaseVerificationState.inactive,
        reason: 'cancelled',
      ),
    );
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      purchaseVerifier: verifier,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(verifier.calls, 1);
    expect(controller.hasRemovedAds, isFalse);
    expect(store.hasRemovedAds, isFalse);
    expect(gateway.completeCalls, 0);
    expect(gateway.mobileAdsInitializeCalls, 1);
  });

  test('server unknown result preserves cached entitlement', () async {
    final gateway = FakeMonetizationGateway()
      ..activePurchases = const [
        MonetizationPurchaseUpdate(
          productId: 'remove_ads',
          status: MonetizationPurchaseStatus.purchased,
          verificationData: 'purchase-token',
          pendingCompletePurchase: false,
          source: 'active-purchase',
        ),
      ];
    final verifier = FakePurchaseVerifier(
      result: const PurchaseVerificationResult(
        state: PurchaseVerificationState.unknown,
        reason: 'verification_unavailable',
      ),
    );
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      purchaseVerifier: verifier,
      eventTracker: ignoreMonetizationEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(verifier.calls, 1);
    expect(controller.hasRemovedAds, isTrue);
    expect(store.hasRemovedAds, isTrue);
    expect(controller.operationalError, contains('verification_unavailable'));
    expect(gateway.completeCalls, 0);
    expect(gateway.mobileAdsInitializeCalls, 0);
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

  test('resuming within 12 hours skips automatic reconciliation', () async {
    var now = DateTime.utc(2026, 8, 26);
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
      clock: () => now,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    gateway.activePurchases = const [];
    now = now.add(const Duration(hours: 11, minutes: 59));
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.hasRemovedAds, isTrue);
    expect(store.hasRemovedAds, isTrue);
    expect(gateway.activePurchaseQueryCalls, 1);
    expect(gateway.mobileAdsInitializeCalls, 0);
  });

  test('resuming at 12 hours reconciles and removes entitlement', () async {
    var now = DateTime.utc(2026, 8, 26);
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
      clock: () => now,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    gateway.activePurchases = const [];
    now = now.add(MonetizationController.automaticVerificationInterval);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.hasRemovedAds, isFalse);
    expect(store.hasRemovedAds, isFalse);
    expect(gateway.activePurchaseQueryCalls, 2);
    expect(gateway.mobileAdsInitializeCalls, 1);
  });

  test('failed automatic attempt is also throttled for 12 hours', () async {
    var now = DateTime.utc(2026, 8, 26);
    final gateway = FakeMonetizationGateway()
      ..activePurchaseQueryError = StateError('Play unavailable');
    final store = MemoryAdEntitlementStore(hasRemovedAds: true);
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: store,
      eventTracker: ignoreMonetizationEvent,
      clock: () => now,
    );
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(gateway.activePurchaseQueryCalls, 1);
    expect(store.lastVerificationAttemptAt, now);

    now = now.add(const Duration(hours: 1));
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);

    expect(gateway.activePurchaseQueryCalls, 1);
    expect(controller.hasRemovedAds, isTrue);
  });

  test(
    'verified purchase persists entitlement and completes transaction',
    () async {
      var now = DateTime.utc(2026, 8, 26);
      final gateway = FakeMonetizationGateway();
      final store = MemoryAdEntitlementStore(lastVerificationAttemptAt: now);
      final verifier = FakePurchaseVerifier();
      final controller = MonetizationController(
        buildConfig: enabledConfig,
        gateway: gateway,
        entitlementStore: store,
        purchaseVerifier: verifier,
        eventTracker: ignoreMonetizationEvent,
        clock: () => now,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(gateway.activePurchaseQueryCalls, 0);

      now = now.add(const Duration(minutes: 5));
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
      expect(verifier.calls, 1);
      expect(store.lastVerificationAttemptAt, now);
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
