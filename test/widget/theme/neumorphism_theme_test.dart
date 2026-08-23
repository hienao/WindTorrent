import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:windwalker/app.dart';
import 'package:windwalker/core/theme/app_theme.dart';
import 'package:windwalker/core/theme/neo_theme_extension.dart';
import 'package:windwalker/features/settings/presentation/controllers/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Mock path_provider channel for GetStorage.init()
    const MethodChannel(
      'plugins.flutter.io/path_provider',
    ).setMockMethodCallHandler((MethodCall methodCall) async {
      if (methodCall.method == 'getApplicationDocumentsDirectory') {
        return '/tmp/test_windwalker_theme';
      }
      return null;
    });
    await GetStorage.init();
  });

  test('AppThemeMode.fromCode resolves persisted values', () {
    expect(AppThemeMode.fromCode('system'), AppThemeMode.system);
    expect(AppThemeMode.fromCode('light'), AppThemeMode.light);
    expect(AppThemeMode.fromCode('dark'), AppThemeMode.dark);
    // Unknown value falls back to system.
    expect(AppThemeMode.fromCode(null), AppThemeMode.system);
    expect(AppThemeMode.fromCode('bogus'), AppThemeMode.system);
  });

  test('edge-to-edge system bar icons follow theme brightness', () {
    final lightStyle = AppTheme.systemUiOverlayStyle(Brightness.light);
    final darkStyle = AppTheme.systemUiOverlayStyle(Brightness.dark);

    expect(lightStyle.statusBarColor, Colors.transparent);
    expect(lightStyle.statusBarIconBrightness, Brightness.dark);
    expect(lightStyle.systemNavigationBarIconBrightness, Brightness.dark);
    expect(lightStyle.systemStatusBarContrastEnforced, isFalse);
    expect(lightStyle.systemNavigationBarContrastEnforced, isFalse);

    expect(darkStyle.statusBarColor, Colors.transparent);
    expect(darkStyle.statusBarIconBrightness, Brightness.light);
    expect(darkStyle.systemNavigationBarIconBrightness, Brightness.light);
    expect(darkStyle.systemStatusBarContrastEnforced, isFalse);
    expect(darkStyle.systemNavigationBarContrastEnforced, isFalse);
  });

  testWidgets('WindTorrentApp exposes NeoThemeTokens in light theme', (
    tester,
  ) async {
    await tester.pumpWidget(const WindTorrentApp());
    await tester.pump();

    // Read the theme from a widget rendered inside MaterialApp's subtree
    // (Theme.of walks up to the nearest Theme ancestor, which is created
    // by MaterialApp itself).
    final BuildContext context = tester.element(find.byType(Scaffold).first);
    final extension = Theme.of(context).extension<NeoThemeTokens>();
    final systemUiRegion = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byKey(const ValueKey<String>('app-edge-to-edge-system-ui')),
    );

    expect(extension, isNotNull);
    expect(extension!.isDark, isFalse);
    expect(systemUiRegion.value.statusBarIconBrightness, Brightness.dark);
    expect(
      systemUiRegion.value.systemNavigationBarIconBrightness,
      Brightness.dark,
    );
  });
}
