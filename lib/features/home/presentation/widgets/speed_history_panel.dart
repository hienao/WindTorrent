import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:windwalker/core/utils/responsive_layout.dart';
import 'package:windwalker/core/utils/format_speed.dart';
import 'package:windwalker/features/home/presentation/controllers/speed_history_store.dart';
import 'package:windwalker/l10n/app_localizations.dart';
import 'package:windwalker/models/downloader.dart';
import 'package:windwalker/models/speed_history.dart';

/// All chart state is presentation-only; samples survive tab changes in the store.
class SpeedHistoryPanel extends StatefulWidget {
  const SpeedHistoryPanel({
    super.key,
    required this.store,
    required this.downloaders,
    required this.activeTasks,
  });

  final SpeedHistoryStore store;
  final List<Downloader> downloaders;
  final int activeTasks;

  @override
  State<SpeedHistoryPanel> createState() => _SpeedHistoryPanelState();
}

class _SpeedHistoryPanelState extends State<SpeedHistoryPanel> {
  int _minutes = 5;
  bool _expanded = false;
  String? _selectedId;
  DateTime? _inspectedAt;
  double _ceiling = 1024;
  DateTime? _shrinkAfter;

  Color _color(String id) {
    // Stable across list reorderings and launches, without persisting UI state.
    final hash = id.codeUnits.fold<int>(0, (value, unit) => value * 31 + unit);
    return HSLColor.fromAHSL(
      1,
      ((hash.abs() % 360) * 137.508) % 360,
      .62,
      Theme.of(context).brightness == Brightness.dark ? .68 : .38,
    ).toColor();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final current = widget.store.current;
      final end = current.at;
      final start = end.subtract(Duration(minutes: _minutes));
      final frames = widget.store.frames
          .where((f) => !f.at.isBefore(start))
          .toList();
      final selected = widget.downloaders
          .where((d) => d.id == _selectedId)
          .firstOrNull;
      final l10n = AppLocalizations.of(context)!;
      final primary = Theme.of(context).colorScheme.primary;
      final maxRate = frames.fold<int>(
        0,
        (value, f) => math.max(value, f.download ?? 0),
      );
      final target = _niceCeiling(maxRate);
      if (target > _ceiling) {
        _ceiling = target;
        _shrinkAfter = null;
      } else if (target < _ceiling) {
        _shrinkAfter ??= end.add(const Duration(seconds: 30));
        if (!end.isBefore(_shrinkAfter!)) {
          _ceiling = target;
          _shrinkAfter = null;
        }
      } else {
        _shrinkAfter = null;
      }
      final inspected = _inspectedAt == null || frames.isEmpty
          ? null
          : frames.reduce(
              (a, b) =>
                  a.at.difference(_inspectedAt!).abs() <=
                      b.at.difference(_inspectedAt!).abs()
                  ? a
                  : b,
            );

      final chart = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                l10n.speedHistory,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              DropdownButton<int>(
                key: const Key('speed-history-window'),
                value: _minutes,
                underline: const SizedBox.shrink(),
                items: [1, 5, 10]
                    .map(
                      (minutes) => DropdownMenuItem(
                        value: minutes,
                        child: Text(l10n.speedHistoryWindow(minutes)),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() {
                  _minutes = value!;
                  _inspectedAt = null;
                }),
              ),
            ],
          ),
          Text(
            '${l10n.totalDownloadSpeed} · ${_speed(current.download)}',
            key: const Key('speed-history-total'),
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            l10n.speedHistoryCoverage(
              current.readings.length,
              current.expectedCount,
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            formatSpeed(_ceiling.round()),
            style: Theme.of(context).textTheme.labelSmall,
          ),
          SizedBox(
            height: 140,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                void inspect(Offset position) => setState(() {
                  final ratio = (position.dx / constraints.maxWidth).clamp(
                    0.0,
                    1.0,
                  );
                  _inspectedAt = start.add(
                    Duration(
                      milliseconds:
                          (end.difference(start).inMilliseconds * ratio)
                              .round(),
                    ),
                  );
                });
                return Semantics(
                  label:
                      '${l10n.speedHistory}. ${l10n.totalDownloadSpeed}: ${_speed(current.download)}. '
                      '${l10n.speedHistoryCoverage(current.readings.length, current.expectedCount)}',
                  child: GestureDetector(
                    key: const Key('speed-history-chart'),
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) => inspect(details.localPosition),
                    onHorizontalDragStart: (details) =>
                        inspect(details.localPosition),
                    onHorizontalDragUpdate: (details) =>
                        inspect(details.localPosition),
                    onDoubleTap: () => setState(() => _inspectedAt = null),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: SpeedCurvePainter(
                          frames: frames,
                          start: start,
                          end: end,
                          ceiling: _ceiling,
                          color: primary,
                          gridColor: Theme.of(context).dividerColor,
                          overlayId: selected?.id,
                          overlayColor: selected == null
                              ? null
                              : _color(selected.id),
                          cursor: inspected?.at,
                        ),
                        child:
                            frames.where((f) => f.download != null).length < 2
                            ? Center(
                                child: Text(
                                  widget.downloaders.isEmpty
                                      ? l10n.noDownloadersYet
                                      : l10n.speedHistoryCollecting,
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.speedHistoryAgo(_minutes),
                style: Theme.of(context).textTheme.labelSmall,
              ),
              Text(
                l10n.speedHistoryNow,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Text('${l10n.totalUploadSpeed}: ${_speed(current.upload)}'),
              Text('${l10n.activeTasks}: ${widget.activeTasks}'),
            ],
          ),
          if (selected != null)
            Text(
              '● ${selected.name}',
              style: TextStyle(
                color: _color(selected.id),
                fontWeight: FontWeight.w600,
              ),
            ),
          if (inspected != null)
            Text(
              '${_time(inspected.at)} · ${l10n.totalDownloadSpeed}: ${_speed(inspected.download)}'
              '${selected == null ? '' : ' · ${selected.name}: ${_speed(inspected.readings[selected.id]?.download)}'}'
              ' · ${l10n.speedHistoryCoverage(inspected.readings.length, inspected.expectedCount)}',
              key: const Key('speed-history-inspection'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (frames.any((f) => f.download != null && !f.complete))
            Text(
              l10n.speedHistoryPartial,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      );

      final rows = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final downloader
              in _expanded ? widget.downloaders : widget.downloaders.take(3))
            _downloaderRow(
              downloader,
              frames,
              current,
              start,
              end,
              selected?.id,
            ),
          if (widget.downloaders.length > 3)
            TextButton(
              key: const Key('speed-history-expand'),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                _expanded
                    ? l10n.speedHistoryCollapse
                    : l10n.speedHistoryExpand(widget.downloaders.length),
              ),
            ),
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >=
                  ResponsiveLayout.tabletBreakpoint - 96) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: chart),
                    const SizedBox(width: 24),
                    Expanded(flex: 2, child: rows),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [chart, const SizedBox(height: 12), rows],
              );
            },
          ),
          if (widget.downloaders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.speedHistoryCompare,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      );
    },
  );

  Widget _downloaderRow(
    Downloader d,
    List<SpeedFrame> frames,
    SpeedFrame current,
    DateTime start,
    DateTime end,
    String? selectedId,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final speed = current.readings[d.id]?.download;
    final color = _color(d.id);
    final selected = d.id == selectedId;
    final maxRate = frames.fold<int>(
      0,
      (value, f) => math.max(value, f.readings[d.id]?.download ?? 0),
    );
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? color.withValues(alpha: .10) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('speed-history-downloader-${d.id}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            _selectedId = selected ? null : d.id;
            _inspectedAt = null;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.check_circle : Icons.circle,
                  size: 12,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        speed == null
                            ? l10n.speedHistoryUnavailable
                            : l10n.online,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: SizedBox(
                    width: 56,
                    height: 30,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: SpeedCurvePainter(
                          frames: frames,
                          start: start,
                          end: end,
                          ceiling: _niceCeiling(maxRate),
                          color: color,
                          downloaderId: d.id,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _speed(speed),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _time(DateTime at) =>
      '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: true)}:${at.second.toString().padLeft(2, '0')}';
}

String _speed(int? speed) => speed == null ? '—' : formatSpeed(speed);

double _niceCeiling(int value) {
  if (value <= 1024) return 1024;
  final power = math.pow(10, (math.log(value) / math.ln10).floor()).toDouble();
  return [1.0, 2.0, 5.0, 10.0].firstWhere((n) => n * power >= value) * power;
}

/// Missing samples and explicit interruptions break paths. Partial totals use
/// dashes, while each downloader sparkline has its own trend-only scale.
class SpeedCurvePainter extends CustomPainter {
  SpeedCurvePainter({
    required this.frames,
    required this.start,
    required this.end,
    required this.ceiling,
    required this.color,
    this.downloaderId,
    this.overlayId,
    this.overlayColor,
    this.gridColor,
    this.cursor,
  });

  final List<SpeedFrame> frames;
  final DateTime start;
  final DateTime end;
  final double ceiling;
  final Color color;
  final String? downloaderId;
  final String? overlayId;
  final Color? overlayColor;
  final Color? gridColor;
  final DateTime? cursor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    double x(DateTime at) =>
        at.difference(start).inMilliseconds /
        end.difference(start).inMilliseconds *
        size.width;
    if (gridColor != null) {
      final grid = Paint()
        ..color = gridColor!
        ..strokeWidth = .5;
      for (var i = 0; i <= 2; i++) {
        final y = 2 + (size.height - 4) * i / 2;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
      }
    }
    void draw(String? id, Color lineColor) {
      Offset? previous;
      SpeedFrame? previousFrame;
      final paint = Paint()
        ..color = lineColor
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (final frame in frames) {
        final value = id == null
            ? frame.download
            : frame.readings[id]?.download;
        if (value == null) {
          previous = null;
          previousFrame = null;
          continue;
        }
        final point = Offset(
          x(frame.at),
          size.height -
              2 -
              (value / ceiling).clamp(0.0, 1.0) * (size.height - 4),
        );
        final interrupted = id == null
            ? frame.breaks.isNotEmpty
            : frame.breaks.contains(id);
        if (previous != null &&
            !interrupted &&
            frame.at.difference(previousFrame!.at) <=
                SpeedHistoryStore.freshness) {
          if (id == null && (!frame.complete || !previousFrame.complete)) {
            final delta = point - previous;
            final length = delta.distance;
            for (double distance = 0; distance < length; distance += 7) {
              canvas.drawLine(
                previous + delta * (distance / length),
                previous + delta * (math.min(distance + 3, length) / length),
                paint,
              );
            }
          } else {
            canvas.drawLine(previous, point, paint);
          }
        }
        canvas.drawCircle(point, 1.8, paint);
        previous = point;
        previousFrame = frame;
      }
    }

    draw(downloaderId, color);
    if (overlayId != null) draw(overlayId, overlayColor!);
    if (cursor != null) {
      canvas.drawLine(
        Offset(x(cursor!), 0),
        Offset(x(cursor!), size.height),
        Paint()
          ..color = color.withValues(alpha: .5)
          ..strokeWidth = 1,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SpeedCurvePainter oldDelegate) =>
      frames != oldDelegate.frames ||
      start != oldDelegate.start ||
      end != oldDelegate.end ||
      ceiling != oldDelegate.ceiling ||
      color != oldDelegate.color ||
      downloaderId != oldDelegate.downloaderId ||
      overlayId != oldDelegate.overlayId ||
      overlayColor != oldDelegate.overlayColor ||
      gridColor != oldDelegate.gridColor ||
      cursor != oldDelegate.cursor;
}
