import 'package:flutter/services.dart';
import 'package:windwalker/features/licensing/domain/pro_license_status.dart';

abstract interface class ProLicenseService {
  Future<ProLicenseStatus> check();
}

class MethodChannelProLicenseService implements ProLicenseService {
  const MethodChannelProLicenseService();

  static const _channel = MethodChannel('com.windtorrent/licensing');

  @override
  Future<ProLicenseStatus> check() async {
    final result = await _channel.invokeMethod<String>('check');
    return switch (result) {
      'licensed' => ProLicenseStatus.licensed,
      'debugLicensed' => ProLicenseStatus.debugLicensed,
      'notLicensed' => ProLicenseStatus.notLicensed,
      'notMarketManaged' => ProLicenseStatus.notMarketManaged,
      'serviceUnavailable' => ProLicenseStatus.serviceUnavailable,
      'misconfigured' => ProLicenseStatus.misconfigured,
      _ => throw StateError('Unsupported Pro license result: $result'),
    };
  }
}
