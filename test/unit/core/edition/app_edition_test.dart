import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/edition/app_edition.dart';

void main() {
  test('free flavor keeps the existing application id', () {
    final edition = AppEdition.fromFlavor('free');

    expect(edition, AppEdition.free);
    expect(edition.packageName, 'com.hienao.windtorrent');
  });

  test('pro flavor uses the independent paid application id', () {
    final edition = AppEdition.fromFlavor('pro');

    expect(edition, AppEdition.pro);
    expect(edition.packageName, 'com.hienao.windtorrent.pro');
    expect(edition.playStoreUri.queryParameters['id'], edition.packageName);
  });

  test('unknown flavors fail fast', () {
    expect(() => AppEdition.fromFlavor('play'), throwsStateError);
  });
}
