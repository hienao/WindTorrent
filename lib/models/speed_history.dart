import 'package:flutter/foundation.dart';

/// A successfully measured remote transfer rate, never a connection fallback.
@immutable
class SpeedReading {
  const SpeedReading(this.at, this.download, this.upload);

  final DateTime at;
  final int download;
  final int upload;
}

/// An aligned frame. Membership and totals are fixed at capture time.
@immutable
class SpeedFrame {
  SpeedFrame({
    required this.at,
    required Map<String, SpeedReading> readings,
    required this.expectedCount,
    Set<String> breaks = const {},
  }) : readings = Map.unmodifiable(readings),
       breaks = Set.unmodifiable(breaks);

  final DateTime at;
  final Map<String, SpeedReading> readings;
  final int expectedCount;
  final Set<String> breaks;

  bool get complete => expectedCount > 0 && readings.length == expectedCount;
  int? get download => readings.isEmpty
      ? null
      : readings.values.fold<int>(0, (sum, rate) => sum + rate.download);
  int? get upload => readings.isEmpty
      ? null
      : readings.values.fold<int>(0, (sum, rate) => sum + rate.upload);
}
