import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/theme/app_theme.dart';
import 'package:windwalker/core/utils/log.dart';
import 'package:windwalker/features/advertising/presentation/controllers/advertising_controller.dart';
import 'package:windwalker/l10n/app_localizations.dart';

typedef OverviewAdBuilder = Widget Function(BuildContext context);

class OverviewAdSlot extends StatelessWidget {
  const OverviewAdSlot({super.key, this.adBuilder});

  final OverviewAdBuilder? adBuilder;

  @override
  Widget build(BuildContext context) {
    final canShowAds = context.select<AdvertisingController, bool>(
      (controller) => controller.canShowAds,
    );
    if (!canShowAds) return const SizedBox.shrink();

    return Semantics(
      key: const Key('overview-ad-slot'),
      container: true,
      label: AppLocalizations.of(context)!.advertisement,
      child: adBuilder?.call(context) ?? const _NativeOverviewBanner(),
    );
  }
}

class _NativeOverviewBanner extends StatefulWidget {
  const _NativeOverviewBanner();

  @override
  State<_NativeOverviewBanner> createState() => _NativeOverviewBannerState();
}

class _NativeOverviewBannerState extends State<_NativeOverviewBanner> {
  static const _viewType = 'com.windtorrent/overview-banner';

  int? _requestedWidth;
  double? _height;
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
            if (mounted) unawaited(_resolveSize(width));
          });
        }

        final height = _height;
        if (height == null || _requestedWidth != width) {
          return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xl),
          child: SizedBox(
            width: width.toDouble(),
            height: height,
            child: AndroidView(
              viewType: _viewType,
              creationParams: <String, Object>{'width': width},
              creationParamsCodec: const StandardMessageCodec(),
            ),
          ),
        );
      },
    );
  }

  Future<void> _resolveSize(int width) async {
    _requestedWidth = width;
    _height = null;
    try {
      final height = await context.read<AdvertisingController>().bannerHeight(
        width.toDouble(),
      );
      if (mounted && _requestedWidth == width) {
        setState(() => _height = height);
      }
    } catch (error, stackTrace) {
      Log.e(
        '计算总览广告尺寸失败',
        error: error,
        stackTrace: stackTrace,
        tag: 'OverviewAdSlot',
      );
    }
  }
}
