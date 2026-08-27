import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/features/monetization/domain/monetization_build_config.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';
import 'package:windwalker/features/monetization/presentation/controllers/monetization_controller.dart';
import 'package:windwalker/features/monetization/presentation/widgets/overview_ad_slot.dart';
import 'package:windwalker/l10n/app_localizations.dart';

import '../../helpers/fake_monetization.dart';

void main() {
  testWidgets('renders injected ad only when monetization is eligible', (
    tester,
  ) async {
    final gateway = FakeMonetizationGateway();
    final controller = MonetizationController(
      buildConfig: const MonetizationBuildConfig(
        enabled: true,
        overviewAdUnitId: 'test-overview',
        removeAdsProductId: 'remove_ads',
      ),
      gateway: gateway,
      entitlementStore: MemoryAdEntitlementStore(),
      eventTracker: ignoreMonetizationEvent,
    );
    await controller.initialize();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en'), Locale('zh'), Locale('ja')],
          home: Scaffold(
            body: OverviewAdSlot(adBuilder: (_) => const Text('injected-ad')),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('overview-ad-slot')), findsOneWidget);
    expect(find.text('injected-ad'), findsOneWidget);

    gateway.emitPurchase(
      const MonetizationPurchaseUpdate(
        productId: 'remove_ads',
        status: MonetizationPurchaseStatus.purchased,
        verificationData: 'signed-receipt',
        pendingCompletePurchase: true,
        source: 'fake-purchase',
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('overview-ad-slot')), findsNothing);
    expect(find.text('injected-ad'), findsNothing);
  });
}
