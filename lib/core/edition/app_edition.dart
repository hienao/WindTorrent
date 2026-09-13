import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

enum AppEdition {
  free(
    flavor: 'free',
    displayName: 'WindTorrent',
    packageName: 'com.hienao.windtorrent',
  ),
  pro(
    flavor: 'pro',
    displayName: 'WindTorrent Pro',
    packageName: 'com.hienao.windtorrent.pro',
  );

  const AppEdition({
    required this.flavor,
    required this.displayName,
    required this.packageName,
  });

  final String flavor;
  final String displayName;
  final String packageName;

  bool get isFree => this == AppEdition.free;
  bool get isPro => this == AppEdition.pro;

  Uri get playStoreUri => Uri.https(
    'play.google.com',
    '/store/apps/details',
    <String, String>{'id': packageName},
  );

  static AppEdition get current =>
      fromFlavor(appFlavor, allowMissing: !kReleaseMode);

  static AppEdition fromFlavor(String? flavor, {bool allowMissing = false}) {
    return switch (flavor) {
      'free' => AppEdition.free,
      'pro' => AppEdition.pro,
      null || '' when allowMissing => AppEdition.free,
      _ => throw StateError(
        'WindTorrent must run with the free or pro flavor; got "$flavor".',
      ),
    };
  }
}
