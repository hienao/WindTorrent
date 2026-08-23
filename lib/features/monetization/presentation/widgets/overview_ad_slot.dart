import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/theme/app_theme.dart';
import 'package:windwalker/core/utils/log.dart';
import 'package:windwalker/features/monetization/presentation/controllers/monetization_controller.dart';
import 'package:windwalker/l10n/app_localizations.dart';
import 'package:windwalker/services/analytics_service.dart';

typedef OverviewAdBuilder = Widget Function(BuildContext context);

class OverviewAdSlot extends StatelessWidget {
  const OverviewAdSlot({super.key, this.adBuilder});

  final OverviewAdBuilder? adBuilder;

  @override
  Widget build(BuildContext context) {
    final canShowAds = context.select<MonetizationController, bool>(
      (controller) => controller.canShowAds,
    );
    if (!canShowAds) return const SizedBox.shrink();

    return Semantics(
      key: const Key('overview-ad-slot'),
      container: true,
      label: AppLocalizations.of(context)!.advertisement,
      child: adBuilder?.call(context) ?? const _GoogleOverviewInlineBanner(),
    );
  }
}

class _GoogleOverviewInlineBanner extends StatefulWidget {
  const _GoogleOverviewInlineBanner();

  @override
  State<_GoogleOverviewInlineBanner> createState() =>
      _GoogleOverviewInlineBannerState();
}

class _GoogleOverviewInlineBannerState
    extends State<_GoogleOverviewInlineBanner> {
  BannerAd? _banner;
  AdSize? _platformSize;
  int? _requestedWidth;
  bool _loadScheduled = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.truncate();
        if (width > 0 && width != _requestedWidth && !_loadScheduled) {
          _loadScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadScheduled = false;
            if (mounted) unawaited(_load(width));
          });
        }

        final banner = _banner;
        final size = _platformSize;
        if (banner == null || size == null) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xl),
          child: Align(
            child: SizedBox(
              width: width.toDouble(),
              height: size.height.toDouble(),
              child: AdWidget(ad: banner),
            ),
          ),
        );
      },
    );
  }

  Future<void> _load(int width) async {
    final previous = _banner;
    _banner = null;
    _platformSize = null;
    _requestedWidth = width;
    if (previous != null) await previous.dispose();
    if (!mounted) return;

    final controller = context.read<MonetizationController>();
    if (!controller.canShowAds) return;

    final size = AdSize.getCurrentOrientationInlineAdaptiveBannerAdSize(width);
    final banner = BannerAd(
      size: size,
      adUnitId: controller.overviewAdUnitId,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) async {
          final loadedBanner = ad as BannerAd;
          final loadedSize = await loadedBanner.getPlatformAdSize();
          if (!mounted || loadedSize == null) {
            await loadedBanner.dispose();
            return;
          }
          setState(() {
            _banner = loadedBanner;
            _platformSize = loadedSize;
          });
        },
        onAdFailedToLoad: (ad, error) {
          Log.w(
            '总览广告加载失败: code=${error.code}, message=${error.message}',
            tag: 'OverviewAdSlot',
          );
          unawaited(ad.dispose());
        },
        onAdImpression: (_) {
          unawaited(
            AnalyticsService.instance.track(
              'ad_impression',
              params: const <String, Object>{
                'placement': 'overview_inline',
                'format': 'inline_adaptive_banner',
              },
            ),
          );
        },
        onPaidEvent: (_, valueMicros, precision, currencyCode) {
          unawaited(
            AnalyticsService.instance.track(
              'ad_paid',
              params: <String, Object>{
                'placement': 'overview_inline',
                'value_micros': valueMicros.toInt(),
                'currency': currencyCode,
                'precision': precision.name,
              },
            ),
          );
        },
      ),
    );
    _banner = banner;
    await banner.load();
  }

  @override
  void dispose() {
    final banner = _banner;
    if (banner != null) unawaited(banner.dispose());
    super.dispose();
  }
}
