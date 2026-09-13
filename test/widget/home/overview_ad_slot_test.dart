import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/edition/app_edition.dart';
import 'package:windwalker/features/advertising/presentation/controllers/advertising_controller.dart';
import 'package:windwalker/features/advertising/presentation/widgets/overview_ad_slot.dart';
import 'package:windwalker/l10n/app_localizations.dart';

import '../../helpers/fake_advertising.dart';

void main() {
  testWidgets('renders injected ad only for an eligible Free build', (
    tester,
  ) async {
    final controller = AdvertisingController(
      edition: AppEdition.free,
      platformSupported: true,
      configService: FakeAdvertisingConfigService(),
      platformService: FakeAdvertisingPlatformService(),
      eventTracker: ignoreAdvertisingEvent,
    );
    addTearDown(controller.dispose);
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
  });
}
