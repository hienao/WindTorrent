import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/core/edition/app_edition.dart';
import 'package:windwalker/features/licensing/data/platform_license_service.dart';
import 'package:windwalker/features/licensing/domain/pro_license_status.dart';
import 'package:windwalker/features/licensing/presentation/controllers/pro_license_controller.dart';

void main() {
  test('Free does not call the Pro licensing service', () async {
    final service = _FakeProLicenseService(ProLicenseStatus.notLicensed);
    final controller = ProLicenseController(
      edition: AppEdition.free,
      service: service,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(service.calls, 0);
    expect(controller.status, ProLicenseStatus.notRequired);
    expect(controller.allowsApp, isTrue);
  });

  test('licensed Pro allows the app', () async {
    final service = _FakeProLicenseService(ProLicenseStatus.licensed);
    final controller = ProLicenseController(
      edition: AppEdition.pro,
      service: service,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(service.calls, 1);
    expect(controller.status, ProLicenseStatus.licensed);
    expect(controller.allowsApp, isTrue);
  });

  test('unlicensed Pro remains behind the license gate', () async {
    final service = _FakeProLicenseService(ProLicenseStatus.notLicensed);
    final controller = ProLicenseController(
      edition: AppEdition.pro,
      service: service,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.status, ProLicenseStatus.notLicensed);
    expect(controller.allowsApp, isFalse);
  });
}

class _FakeProLicenseService implements ProLicenseService {
  _FakeProLicenseService(this.result);

  final ProLicenseStatus result;
  int calls = 0;

  @override
  Future<ProLicenseStatus> check() async {
    calls += 1;
    return result;
  }
}
