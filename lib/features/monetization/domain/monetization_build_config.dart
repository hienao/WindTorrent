import 'package:flutter/foundation.dart';
import 'package:windwalker/core/config/build_channel_config.dart';

class MonetizationBuildConfig {
  const MonetizationBuildConfig({
    required this.enabled,
    required this.overviewAdUnitId,
    required this.removeAdsProductId,
  });

  factory MonetizationBuildConfig.fromBuildEnvironment() {
    final channel = BuildChannelConfig.fromBuildEnvironment();
    const releaseAdUnitId = String.fromEnvironment('ADMOB_OVERVIEW_AD_UNIT_ID');
    const removeAdsProductId = String.fromEnvironment(
      'REMOVE_ADS_PRODUCT_ID',
      defaultValue: 'remove_ads',
    );

    final enabled = channel.usesGooglePlay;
    if (enabled && kReleaseMode && releaseAdUnitId.isEmpty) {
      throw StateError('Play release requires ADMOB_OVERVIEW_AD_UNIT_ID.');
    }

    return MonetizationBuildConfig(
      enabled: enabled,
      overviewAdUnitId: kDebugMode
          ? androidInlineAdaptiveTestAdUnitId
          : releaseAdUnitId,
      removeAdsProductId: removeAdsProductId,
    );
  }

  static const androidInlineAdaptiveTestAdUnitId =
      'ca-app-pub-3940256099942544/9214589741';

  final bool enabled;
  final String overviewAdUnitId;
  final String removeAdsProductId;
}
