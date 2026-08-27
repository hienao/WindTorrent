import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/features/home/presentation/pages/profile_tab.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('profile summary uses the WindTorrent app icon', (tester) async {
    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        child: const ProfileTab(),
      ),
    );
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image).first);
    expect(
      (image.image as AssetImage).assetName,
      'assets/branding/app_icon_master.png',
    );
    expect(find.byIcon(Icons.download_rounded), findsNothing);
  });

  testWidgets('Contact Developer opens the support email address', (
    tester,
  ) async {
    Uri? openedUri;

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        child: ProfileTab(
          externalLinkOpener: (uri) async {
            openedUri = uri;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.supportEmail), findsOneWidget);
    await tester.ensureVisible(find.text('Contact Developer'));
    await tester.tap(find.text('Contact Developer'));
    await tester.pump();

    expect(
      openedUri,
      Uri(
        scheme: 'mailto',
        path: AppConstants.supportEmail,
        queryParameters: const <String, String>{
          'subject': AppConstants.supportEmailSubject,
        },
      ),
    );
  });
}
