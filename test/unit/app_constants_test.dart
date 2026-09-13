import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/constants/app_constants.dart';

void main() {
  group('支持入口常量', () {
    test('privacyPolicyUrl 是合法的 https URL', () {
      final uri = Uri.parse(AppConstants.privacyPolicyUrl);
      expect(uri.scheme, 'https');
      expect(uri.host, 'hienao-apps.pages.dev');
      expect(uri.path, '/windtorrent/privacy/');
    });

    test('supportEmail 指向开发者反馈邮箱', () {
      expect(AppConstants.supportEmail, 'shiwentao666@gmail.com');
      expect(AppConstants.supportEmailSubject, '[WindTorrent Feedback]');
    });

    test('playStoreUrl 指向正确的包名', () {
      final uri = Uri.parse(AppConstants.playStoreUrl);
      expect(uri.scheme, 'https');
      expect(uri.host, 'play.google.com');
      expect(uri.queryParameters['id'], 'com.hienao.windtorrent');
    });
  });
}
