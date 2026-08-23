import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/features/monetization/domain/monetization_build_config.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';
import 'package:windwalker/features/monetization/presentation/controllers/monetization_controller.dart';

import '../../../helpers/fake_monetization.dart';

void main() {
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

    await controller.initialize();

    expect(controller.canShowAds, isFalse);
    expect(gateway.consentUpdateCalls, 0);
    expect(gateway.mobileAdsInitializeCalls, 0);
  });

  test('cached entitlement suppresses ads before purchase restore', () async {
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: enabledConfig,
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(hasRemovedAds: true),
      eventTracker: ignoreMonetizationEvent,
    );

    await controller.initialize();

    expect(controller.hasRemovedAds, isTrue);
    expect(controller.canShowAds, isFalse);
    expect(gateway.consentUpdateCalls, 0);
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
