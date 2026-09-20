import 'package:flutter_test/flutter_test.dart';
import 'package:windwalker/features/home/presentation/controllers/speed_history_store.dart';

void main() {
  late DateTime now;
  late SpeedHistoryStore store;
  setUp(() {
    now = DateTime(2026, 9, 21, 12);
    store = SpeedHistoryStore(clock: () => now)..track(['a', 'b']);
  });
  tearDown(() => store.dispose());

  test(
    'aligns asynchronous rates, distinguishes missing from measured zero',
    () {
      expect(store.current.download, isNull);
      store.record('a', download: 100, upload: 10);
      expect(store.current.download, 100);
      expect(store.current.complete, false);
      now = now.add(const Duration(seconds: 1));
      store.record('b', download: 0, upload: 2);
      expect(store.frames.length, 1);
      expect(store.current.download, 100);
      expect(store.current.upload, 12);
      expect(store.current.complete, true);
      expect(store.current.readings['b']!.download, 0);
    },
  );

  test('unchanged successful polls are still timestamped samples', () {
    store.record('a', download: 100, upload: 0);
    now = now.add(const Duration(seconds: 5));
    store.record('a', download: 100, upload: 0);
    expect(store.frames.length, 2);
    expect(store.frames.last.readings['a']!.at, now);
  });

  test('expires samples even if all requests hang or are in backoff', () {
    store.record('a', download: 100, upload: 0);
    now = now.add(SpeedHistoryStore.freshness);
    store.advance();
    expect(store.current.download, isNull);
    expect(store.frames.last.download, isNull);
    expect(store.frames.first.download, 100);
  });

  test(
    'failure immediately invalidates rate and preserves same-bucket gap',
    () {
      store.record('a', download: 100, upload: 0);
      now = now.add(const Duration(seconds: 5));
      store.unavailable('a');
      expect(store.current.download, isNull);
      store.record('a', download: 200, upload: 0);
      expect(store.frames.last.breaks, contains('a'));
      expect(store.frames.last.download, 200);
    },
  );

  test('background replies ignored; resume requires fresh samples', () {
    store.record('a', download: 100, upload: 0);
    store.pause();
    store.record('a', download: 999, upload: 0);
    expect(store.current.download, isNull);
    now = now.add(const Duration(minutes: 2));
    store.resume();
    expect(store.current.download, isNull);
    store.record('a', download: 50, upload: 0);
    expect(store.frames.last.breaks, contains('a'));
    expect(store.current.download, 50);
  });

  test('membership changes do not recalculate previous aggregate totals', () {
    store.record('a', download: 100, upload: 10);
    store.record('b', download: 200, upload: 20);
    now = now.add(const Duration(seconds: 5));
    store.track(['a']);
    expect(store.frames.first.download, 300);
    expect(store.frames.first.expectedCount, 2);
    expect(store.current.download, 100);
    expect(store.current.expectedCount, 1);
    store.record('b', download: 999, upload: 0);
    expect(store.current.download, 100);
  });

  test('ten-minute buffer remains bounded under frequent manual refreshes', () {
    for (var i = 0; i < 1300; i++) {
      now = now.add(const Duration(seconds: 1));
      store.record('a', download: i, upload: 0);
      store.record('b', download: i, upload: 0);
    }
    expect(store.frames.length, lessThanOrEqualTo(121));
    expect(
      store.frames.first.at.isBefore(now.subtract(SpeedHistoryStore.retention)),
      false,
    );
    now = now.add(const Duration(minutes: 11));
    store.advance();
    expect(store.frames.length, 1);
    expect(store.current.download, isNull);
  });

  test('exposed collections cannot be mutated by consumers', () {
    expect(() => store.frames.clear(), throwsUnsupportedError);
    expect(() => store.current.readings.clear(), throwsUnsupportedError);
  });
}
