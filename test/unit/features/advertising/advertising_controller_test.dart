import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/edition/app_edition.dart';
import 'package:windwalker/features/advertising/domain/advertising_models.dart';
import 'package:windwalker/features/advertising/presentation/controllers/advertising_controller.dart';

import '../../../helpers/fake_advertising.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Pro never touches advertising services', () async {
    final config = FakeAdvertisingConfigService();
    final platform = FakeAdvertisingPlatformService();
    final controller = AdvertisingController(
      edition: AppEdition.pro,
      platformSupported: true,
      configService: config,
      platformService: platform,
      eventTracker: ignoreAdvertisingEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.phase, AdvertisingPhase.disabled);
    expect(controller.canShowAds, isFalse);
    expect(config.fetchCalls, 0);
    expect(platform.prepareCalls, 0);
  });

  test('eligible Free build initializes consent and ads', () async {
    final config = FakeAdvertisingConfigService();
    final platform = FakeAdvertisingPlatformService();
    final controller = AdvertisingController(
      edition: AppEdition.free,
      platformSupported: true,
      configService: config,
      platformService: platform,
      eventTracker: ignoreAdvertisingEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.phase, AdvertisingPhase.ready);
    expect(controller.canShowAds, isTrue);
    expect(controller.privacyOptionsRequired, isTrue);
    expect(config.fetchCalls, 1);
    expect(platform.prepareCalls, 1);
  });

  test('new Free install stays ad-free for seven days', () async {
    var now = DateTime.utc(2026, 8, 7, 23, 59);
    final platform = FakeAdvertisingPlatformService();
    final controller = AdvertisingController(
      edition: AppEdition.free,
      platformSupported: true,
      configService: FakeAdvertisingConfigService(),
      platformService: platform,
      eventTracker: ignoreAdvertisingEvent,
      clock: () => now,
      installTime: DateTime.utc(2026, 8, 1),
    );
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(controller.isInAdFreeInstallPeriod, isTrue);
    expect(controller.canShowAds, isFalse);
    expect(platform.prepareCalls, 0);

    now = DateTime.utc(2026, 8, 8);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.canShowAds, isTrue);
    expect(platform.prepareCalls, 1);
  });

  test('remote kill switch prevents native advertising setup', () async {
    final config = FakeAdvertisingConfigService()..adsEnabled = false;
    final platform = FakeAdvertisingPlatformService();
    final controller = AdvertisingController(
      edition: AppEdition.free,
      platformSupported: true,
      configService: config,
      platformService: platform,
      eventTracker: ignoreAdvertisingEvent,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.canShowAds, isFalse);
    expect(platform.prepareCalls, 0);
  });

  test('privacy options refresh advertising state', () async {
    final platform = FakeAdvertisingPlatformService();
    final controller = AdvertisingController(
      edition: AppEdition.free,
      platformSupported: true,
      configService: FakeAdvertisingConfigService(),
      platformService: platform,
      eventTracker: ignoreAdvertisingEvent,
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    platform.state = AdvertisingConsentState.unavailable;
    await controller.showPrivacyOptions();

    expect(platform.privacyOptionsCalls, 1);
    expect(controller.canShowAds, isFalse);
    expect(controller.privacyOptionsRequired, isFalse);
  });
}
