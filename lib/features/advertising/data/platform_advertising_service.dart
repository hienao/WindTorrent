import 'package:flutter/services.dart';
import 'package:windwalker/features/advertising/domain/advertising_models.dart';

abstract interface class AdvertisingPlatformService {
  Future<AdvertisingConsentState> prepare();

  Future<AdvertisingConsentState> showPrivacyOptions();

  Future<double> bannerHeight(double width);
}

class MethodChannelAdvertisingPlatformService
    implements AdvertisingPlatformService {
  const MethodChannelAdvertisingPlatformService();

  static const _channel = MethodChannel('com.windtorrent/advertising');

  @override
  Future<AdvertisingConsentState> prepare() async {
    final response = await _channel.invokeMapMethod<Object?, Object?>(
      'prepare',
    );
    if (response == null) {
      throw StateError('Advertising bridge returned no preparation state.');
    }
    return AdvertisingConsentState.fromMap(response);
  }

  @override
  Future<AdvertisingConsentState> showPrivacyOptions() async {
    final response = await _channel.invokeMapMethod<Object?, Object?>(
      'showPrivacyOptions',
    );
    if (response == null) {
      throw StateError('Advertising bridge returned no privacy state.');
    }
    return AdvertisingConsentState.fromMap(response);
  }

  @override
  Future<double> bannerHeight(double width) async {
    final height = await _channel.invokeMethod<num>(
      'bannerHeight',
      <String, Object>{'width': width.round()},
    );
    if (height == null || height <= 0) {
      throw StateError('Advertising bridge returned an invalid banner height.');
    }
    return height.toDouble();
  }
}
