import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/features/update/data/disabled_update_service.dart';
import 'package:windwalker/features/update/domain/update_check_result.dart';

void main() {
  const service = DisabledUpdateService();

  test('reports unsupported without offering update checks', () async {
    expect(service.supportsUpdateChecks, isFalse);
    expect(service.source, UpdateSource.disabled);

    final result = await service.checkForUpdate();

    expect(result.status, UpdateCheckStatus.unsupported);
  });

  test('fails fast when an update page is requested', () {
    expect(
      () => service.openUpdatePage(const UpdateCheckResult.unsupported()),
      throwsStateError,
    );
  });
}
