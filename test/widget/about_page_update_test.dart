import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/core/theme/neo_components.dart';
import 'package:windwalker/core/config/build_channel_config.dart';
import 'package:windwalker/features/settings/presentation/pages/about_page.dart';
import 'package:windwalker/features/update/domain/update_check_result.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('About page opens the WindTorrent GitHub repository', (
    tester,
  ) async {
    Uri? openedUri;

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        child: AboutPage(
          externalLinkOpener: (uri) async {
            openedUri = uri;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GitHub Repository'), findsOneWidget);
    expect(find.text(AppConstants.githubRepositoryUrl), findsOneWidget);
    await tester.ensureVisible(find.text('GitHub Repository'));
    await tester.tap(find.text('GitHub Repository'));
    await tester.pump();

    expect(openedUri, Uri.parse(AppConstants.githubRepositoryUrl));
  });

  testWidgets('About page shows check update tile and update status', (
    tester,
  ) async {
    final updateController = buildUpdateControllerForTest(
      result: const UpdateCheckResult.available(2026061501),
      shouldOfferDialog: false,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        updateController: updateController,
        initialLocation: '/about',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('WindTorrent'), findsWidgets);
    expect(find.byType(NeoCard), findsWidgets);
    expect(find.byType(NeoSettingRow), findsWidgets);
    expect(find.text('Check for Updates'), findsOneWidget);
    expect(find.text('New version available'), findsOneWidget);
  });

  testWidgets('About page shows unavailable text when status is unknown', (
    tester,
  ) async {
    final updateController = buildUpdateControllerForTest(
      result: const UpdateCheckResult.unknown(),
      shouldOfferDialog: false,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        updateController: updateController,
        initialLocation: '/about',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Couldn't check for updates"), findsOneWidget);
    expect(find.text("You're up to date"), findsNothing);
  });

  testWidgets('About page shows Neo update dialog when update is available', (
    tester,
  ) async {
    final updateController = buildUpdateControllerForTest(
      result: const UpdateCheckResult.available(2026061501),
      shouldOfferDialog: false,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        updateController: updateController,
        initialLocation: '/about',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Check for Updates'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(NeoCard), findsWidgets);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Open Google Play'), findsOneWidget);
  });

  testWidgets('About page shows GitHub Beta update source', (tester) async {
    final updateController = buildUpdateControllerForTest(
      result: const UpdateCheckResult.available(2026081905),
      shouldOfferDialog: false,
      source: UpdateSource.githubRelease,
      track: ReleaseTrack.beta,
    );

    await tester.pumpWidget(
      createTestApp(
        downloaderController: MockDownloaderController(),
        updateController: updateController,
        initialLocation: '/about',
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Check for Updates'));
    await tester.pumpAndSettle();

    expect(
      find.text('A newer WindTorrent Beta version is available on GitHub.'),
      findsOneWidget,
    );
    expect(find.text('Open Google Play'), findsOneWidget);
  });
}
