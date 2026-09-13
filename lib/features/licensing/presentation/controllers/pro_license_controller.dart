import 'package:flutter/foundation.dart';
import 'package:windwalker/core/edition/app_edition.dart';
import 'package:windwalker/core/utils/log.dart';
import 'package:windwalker/features/licensing/data/platform_license_service.dart';
import 'package:windwalker/features/licensing/domain/pro_license_status.dart';

class ProLicenseController extends ChangeNotifier {
  ProLicenseController({AppEdition? edition, ProLicenseService? service})
    : _edition = edition ?? AppEdition.current,
      _service = service ?? const MethodChannelProLicenseService(),
      _status = (edition ?? AppEdition.current).isPro
          ? ProLicenseStatus.checking
          : ProLicenseStatus.notRequired;

  static const _tag = 'ProLicenseController';

  final AppEdition _edition;
  final ProLicenseService _service;
  ProLicenseStatus _status;
  bool _checking = false;

  ProLicenseStatus get status => _status;
  bool get allowsApp => switch (_status) {
    ProLicenseStatus.notRequired ||
    ProLicenseStatus.licensed ||
    ProLicenseStatus.debugLicensed => true,
    _ => false,
  };

  Future<void> initialize() => refresh();

  Future<void> refresh() async {
    if (!_edition.isPro || _checking) return;
    _checking = true;
    _status = ProLicenseStatus.checking;
    notifyListeners();
    try {
      _status = await _service.check();
    } catch (error, stackTrace) {
      _status = ProLicenseStatus.serviceUnavailable;
      Log.e('Pro 许可检查失败', error: error, stackTrace: stackTrace, tag: _tag);
    } finally {
      _checking = false;
      notifyListeners();
    }
  }
}
