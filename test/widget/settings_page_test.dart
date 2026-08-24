import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:windwalker/core/theme/neo_components.dart';
import 'package:windwalker/features/downloaders/presentation/controllers/downloader_controller.dart';
import 'package:windwalker/features/monetization/domain/monetization_build_config.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';
import 'package:windwalker/features/monetization/presentation/controllers/monetization_controller.dart';
import 'package:windwalker/features/settings/presentation/controllers/settings_controller.dart';

import '../helpers/fake_monetization.dart';
import 'test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'getApplicationDocumentsDirectory' ||
                methodCall.method == 'getApplicationSupportDirectory') {
              return '/tmp/test_windwalker';
            }
            return null;
          },
        );
    await GetStorage.init();
  });

  group('SettingsPage', () {
    late DownloaderController downloaderController;
    late SettingsController settingsController;

    setUp(() {
      downloaderController = MockDownloaderController();
      settingsController = SettingsController();
    });

    testWidgets('shows settings and local JSON backup rows', (tester) async {
      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.byType(NeoPageHeader), findsOneWidget);
      expect(find.text('Theme mode'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Backup & Restore'), findsOneWidget);
      expect(find.text('Export configuration to JSON'), findsOneWidget);
      expect(find.text('Import configuration from JSON'), findsOneWidget);
      expect(find.textContaining('WebDAV'), findsNothing);
    });

    testWidgets('tapping export starts local export', (tester) async {
      final backupController = FakeSettingsBackupController();
      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          settingsBackupController: backupController,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Export configuration to JSON'));
      await tester.pump();

      expect(backupController.exportCalls, 1);
    });

    testWidgets('import requires confirmation before opening picker', (
      tester,
    ) async {
      final backupController = FakeSettingsBackupController();
      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          settingsBackupController: backupController,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import configuration from JSON'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm import and replace'), findsOneWidget);
      expect(
        find.text('This will replace all current downloader configurations.'),
        findsOneWidget,
      );
      expect(backupController.importCalls, 0);

      await tester.tap(find.text('Select JSON file'));
      await tester.pumpAndSettle();

      expect(backupController.importCalls, 1);
    });

    testWidgets('shows credential and validation warnings', (tester) async {
      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Includes downloader addresses and credentials'),
        findsOneWidget,
      );
      expect(
        find.text('The file is validated before any configuration is replaced'),
        findsOneWidget,
      );
    });

    testWidgets('Play build exposes remove ads, restore, and privacy choices', (
      tester,
    ) async {
      final gateway = FakeMonetizationGateway();
      final monetization = MonetizationController(
        buildConfig: const MonetizationBuildConfig(
          enabled: true,
          overviewAdUnitId: 'test-overview',
          removeAdsProductId: 'remove_ads',
        ),
        gateway: gateway,
        entitlementStore: MemoryAdEntitlementStore(),
        eventTracker: ignoreMonetizationEvent,
      );
      await monetization.initialize();

      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          monetizationController: monetization,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Support & Ads'), findsOneWidget);
      expect(find.text('Remove ads permanently'), findsOneWidget);
      expect(find.text(r'One-time purchase · $2.99'), findsOneWidget);
      expect(find.text('Restore purchases'), findsOneWidget);
      expect(find.text('Reset ad-removal purchase (Debug)'), findsOneWidget);
      expect(find.text('Ad privacy options'), findsOneWidget);

      await tester.tap(find.text('Remove ads permanently'));
      await tester.pump();

      expect(gateway.purchaseCalls, 1);
    });

    testWidgets('Debug reset requires confirmation and consumes purchase', (
      tester,
    ) async {
      const purchase = MonetizationPurchaseUpdate(
        productId: 'remove_ads',
        status: MonetizationPurchaseStatus.purchased,
        verificationData: 'signed-receipt',
        pendingCompletePurchase: false,
        source: 'active-purchase',
      );
      final gateway = FakeMonetizationGateway()
        ..activePurchases = const [purchase];
      final monetization = MonetizationController(
        buildConfig: const MonetizationBuildConfig(
          enabled: true,
          overviewAdUnitId: 'test-overview',
          removeAdsProductId: 'remove_ads',
        ),
        gateway: gateway,
        entitlementStore: MemoryAdEntitlementStore(hasRemovedAds: true),
        eventTracker: ignoreMonetizationEvent,
      );
      await monetization.initialize();

      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          monetizationController: monetization,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      final resetRow = find.text('Reset ad-removal purchase (Debug)');
      await tester.ensureVisible(resetRow);
      await tester.tap(resetRow);
      await tester.pumpAndSettle();

      expect(find.text('Reset the ad-removal purchase?'), findsOneWidget);
      expect(gateway.consumeCalls, 0);

      await tester.tap(find.text('Reset purchase'));
      await tester.pumpAndSettle();

      expect(gateway.consumeCalls, 1);
      expect(monetization.hasRemovedAds, isFalse);
      expect(
        find.text('Ad-removal purchase reset. It can now be purchased again.'),
        findsOneWidget,
      );
    });

    testWidgets('canceling Play purchase re-enables remove ads row', (
      tester,
    ) async {
      final gateway = FakeMonetizationGateway();
      final monetization = MonetizationController(
        buildConfig: const MonetizationBuildConfig(
          enabled: true,
          overviewAdUnitId: 'test-overview',
          removeAdsProductId: 'remove_ads',
        ),
        gateway: gateway,
        entitlementStore: MemoryAdEntitlementStore(),
        eventTracker: ignoreMonetizationEvent,
      );
      await monetization.initialize();

      await tester.pumpWidget(
        createTestApp(
          downloaderController: downloaderController,
          settingsController: settingsController,
          monetizationController: monetization,
          initialLocation: '/settings',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Remove ads permanently'));
      await tester.pump();

      expect(gateway.purchaseCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gateway.emitPurchase(
        const MonetizationPurchaseUpdate(
          productId: '',
          status: MonetizationPurchaseStatus.canceled,
          verificationData: '',
          pendingCompletePurchase: false,
          source: 'fake-cancellation',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text('Remove ads permanently'));
      await tester.pump();
      expect(gateway.purchaseCalls, 2);
    });
  });
}
