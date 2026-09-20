import 'package:flutter/foundation.dart';
import 'package:windwalker/models/speed_history.dart';

/// Bounded, foreground-only rate history. The realtime coordinator owns time
/// and sampling; this store performs no IO and starts no timers.
class SpeedHistoryStore extends ChangeNotifier {
  SpeedHistoryStore({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const retention = Duration(minutes: 10);
  static const cadence = Duration(seconds: 5);
  static const freshness = Duration(seconds: 15);
  final DateTime Function() _clock;
  final Map<String, SpeedReading> _latest = {};
  final List<SpeedFrame> _frames = [];
  Set<String> _ids = {};
  bool _paused = false;

  List<SpeedFrame> get frames => List.unmodifiable(_frames);
  SpeedFrame get current => _frame(_clock());

  void track(Iterable<String> ids) {
    final next = ids.toSet();
    if (setEquals(next, _ids)) return;
    final changed = {..._ids.difference(next), ...next.difference(_ids)};
    _ids = next;
    _latest.removeWhere((id, _) => !next.contains(id));
    _capture(breaks: changed);
  }

  void record(String id, {required int download, required int upload}) {
    if (_paused || !_ids.contains(id)) return;
    final now = _clock();
    final previous = _latest[id];
    final expired =
        previous != null && now.difference(previous.at) >= freshness;
    _latest[id] = SpeedReading(now, download, upload);
    _capture(breaks: expired ? {id} : const {});
  }

  void unavailable(String id) {
    if (!_ids.contains(id)) return;
    _latest.remove(id);
    _capture(breaks: {id});
  }

  void pause() {
    _paused = true;
    _latest.clear();
    _capture(breaks: _ids);
  }

  void resume() {
    _paused = false;
    _capture(breaks: _ids);
  }

  /// Called even during network backoff/in-flight requests, so stale rates expire.
  void advance() => _capture();

  SpeedFrame _frame(DateTime now, {Set<String> breaks = const {}}) =>
      SpeedFrame(
        at: now,
        expectedCount: _ids.length,
        readings: Map.fromEntries(
          _latest.entries.where((entry) {
            final age = now.difference(entry.value.at);
            return !_paused && age >= Duration.zero && age < freshness;
          }),
        ),
        breaks: breaks,
      );

  void _capture({Set<String> breaks = const {}}) {
    final now = _clock();
    final cutoff = now.subtract(retention);
    _frames.removeWhere((frame) => frame.at.isBefore(cutoff));
    final bucket = now.millisecondsSinceEpoch ~/ cadence.inMilliseconds;
    // Coalesce asynchronous replies/manual refreshes into one five-second
    // bucket. Preserve interruptions even when recovery is in the same bucket.
    if (_frames.isNotEmpty &&
        _frames.last.at.millisecondsSinceEpoch ~/ cadence.inMilliseconds ==
            bucket) {
      final previous = _frames.removeLast();
      breaks = {...previous.breaks, ...breaks};
    }
    _frames.add(_frame(now, breaks: breaks));
    notifyListeners();
  }
}
