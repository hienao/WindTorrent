import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:windwalker/core/theme/neo_theme_extension.dart';
import 'package:windwalker/core/utils/format_speed.dart';
import 'package:windwalker/core/utils/responsive_layout.dart';
import 'package:windwalker/features/home/presentation/controllers/speed_history_store.dart';
import 'package:windwalker/l10n/app_localizations.dart';
import 'package:windwalker/models/downloader.dart';
import 'package:windwalker/models/speed_history.dart';

/// Compact rate dashboard. Sampling stays in [SpeedHistoryStore]; this widget
/// owns only range, selection and inspection state.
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

  static const _seriesHues = <double>[145, 28, 278, 190, 338, 64, 225, 8];

  Color _seriesColor(String id) {
    final configuredIndex = widget.downloaders.indexWhere(
      (downloader) => downloader.id == id,
    );
    final fallback = id.codeUnits.fold<int>(
      0,
      (value, unit) => value * 31 + unit,
    );
    final paletteIndex = configuredIndex >= 0
        ? configuredIndex
        : fallback.abs();
    return HSLColor.fromAHSL(
      1,
      _seriesHues[paletteIndex % _seriesHues.length],
      .64,
      Theme.of(context).brightness == Brightness.dark ? .66 : .42,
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
          .where((frame) => !frame.at.isBefore(start))
          .toList(growable: false);
      final selected = widget.downloaders
          .where((downloader) => downloader.id == _selectedId)
          .firstOrNull;
      final inspected = _nearestInspectedFrame(frames);
      final ceiling = _resolveCeiling(frames, end);
      final wide =
          MediaQuery.sizeOf(context).width >= ResponsiveLayout.tabletBreakpoint;

      final overview = _buildOverview(
        current: current,
        frames: frames,
        start: start,
        end: end,
        ceiling: ceiling,
        selected: selected,
        inspected: inspected,
      );
      final downloaderList = _buildDownloaderList(
        current: current,
        frames: frames,
        start: start,
        end: end,
        selectedId: selected?.id,
      );

      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 7, child: overview),
            const SizedBox(width: 28),
            Expanded(flex: 5, child: downloaderList),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [overview, const SizedBox(height: 20), downloaderList],
      );
    },
  );

  Widget _buildOverview({
    required SpeedFrame current,
    required List<SpeedFrame> frames,
    required DateTime start,
    required DateTime end,
    required double ceiling,
    required Downloader? selected,
    required SpeedFrame? inspected,
  }) {
    final theme = Theme.of(context);
    final tokens = theme.extension<NeoThemeTokens>()!;
    final l10n = AppLocalizations.of(context)!;
    final hasEnoughData =
        frames.where((frame) => frame.download != null).length >= 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.speedHistory,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: tokens.mutedForeground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _speed(current.download),
                      key: const Key('speed-history-total'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 34,
                        height: 1.05,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _RangeSelector(
              selected: _minutes,
              onSelected: (minutes) => setState(() {
                _minutes = minutes;
                _inspectedAt = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          height: 172,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: tokens.recessedSurface.withValues(
              alpha: tokens.isDark ? .72 : .62,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: tokens.highlightColor.withValues(
                alpha: tokens.isDark ? .08 : .55,
              ),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              void inspect(Offset position) => setState(() {
                final ratio = (position.dx / constraints.maxWidth).clamp(
                  0.0,
                  1.0,
                );
                _inspectedAt = start.add(
                  Duration(
                    milliseconds: (end.difference(start).inMilliseconds * ratio)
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
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: SpeedCurvePainter(
                            frames: frames,
                            start: start,
                            end: end,
                            ceiling: ceiling,
                            color: tokens.primaryAccent,
                            overlayId: selected?.id,
                            overlayColor: selected == null
                                ? null
                                : _seriesColor(selected.id),
                            cursor: inspected?.at,
                            gridColor: tokens.mutedForeground.withValues(
                              alpha: .14,
                            ),
                            fill: true,
                          ),
                        ),
                      ),
                      if (!hasEnoughData)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              widget.downloaders.isEmpty
                                  ? l10n.noDownloadersYet
                                  : l10n.speedHistoryCollecting,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: tokens.mutedForeground,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.speedHistoryAgo(_minutes),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tokens.mutedForeground,
                              ),
                            ),
                            Text(
                              l10n.speedHistoryNow,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tokens.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (inspected != null)
                        Positioned(
                          left: 10,
                          top: 10,
                          child: _InspectionBubble(
                            frame: inspected,
                            selected: selected,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _CompactMetric(
                icon: Icons.north_east_rounded,
                label: l10n.speedHistoryUploadShort,
                value: _speed(current.upload),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactMetric(
                icon: Icons.bolt_rounded,
                label: l10n.activeTasks,
                value: '${widget.activeTasks}',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactMetric(
                icon: current.complete
                    ? Icons.cloud_done_rounded
                    : Icons.cloud_sync_rounded,
                label: l10n.speedHistoryDataCoverageLabel,
                value: '${current.readings.length}/${current.expectedCount}',
                accent: current.complete,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDownloaderList({
    required SpeedFrame current,
    required List<SpeedFrame> frames,
    required DateTime start,
    required DateTime end,
    required String? selectedId,
  }) {
    final theme = Theme.of(context);
    final tokens = theme.extension<NeoThemeTokens>()!;
    final l10n = AppLocalizations.of(context)!;
    final visible = _expanded
        ? widget.downloaders
        : widget.downloaders.take(3).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.downloadersTab,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (widget.downloaders.isNotEmpty)
              Text(
                '${visible.length}/${widget.downloaders.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: tokens.mutedForeground,
                ),
              ),
            if (widget.downloaders.length > 3)
              Tooltip(
                message: _expanded
                    ? l10n.speedHistoryCollapse
                    : l10n.speedHistoryExpand(widget.downloaders.length),
                child: InkResponse(
                  key: const Key('speed-history-expand'),
                  radius: 22,
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: AnimatedRotation(
                      turns: _expanded ? .5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: const Icon(Icons.expand_more_rounded, size: 20),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (widget.downloaders.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Text(
              l10n.noDownloadersYet,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.mutedForeground,
              ),
            ),
          )
        else
          for (var index = 0; index < visible.length; index++) ...[
            _DownloaderRateRow(
              downloader: visible[index],
              reading: current.readings[visible[index].id],
              frames: frames,
              start: start,
              end: end,
              selected: visible[index].id == selectedId,
              color: _seriesColor(visible[index].id),
              onTap: () => setState(() {
                _selectedId = visible[index].id == selectedId
                    ? null
                    : visible[index].id;
                _inspectedAt = null;
              }),
            ),
            if (index != visible.length - 1)
              Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: tokens.mutedForeground.withValues(alpha: .10),
              ),
          ],
      ],
    );
  }

  SpeedFrame? _nearestInspectedFrame(List<SpeedFrame> frames) {
    if (_inspectedAt == null || frames.isEmpty) return null;
    return frames.reduce(
      (left, right) =>
          left.at.difference(_inspectedAt!).abs() <=
              right.at.difference(_inspectedAt!).abs()
          ? left
          : right,
    );
  }

  double _resolveCeiling(List<SpeedFrame> frames, DateTime end) {
    final maxRate = frames.fold<int>(
      0,
      (value, frame) => math.max(value, frame.download ?? 0),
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
    return _ceiling;
  }
}

class _RangeSelector extends StatelessWidget {
  const _RangeSelector({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: l10n.speedHistoryWindow(selected),
      child: Container(
        key: const Key('speed-history-window'),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: tokens.recessedSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final minutes in const [1, 5, 10])
              InkWell(
                key: ValueKey('speed-history-window-$minutes'),
                borderRadius: BorderRadius.circular(9),
                onTap: () => onSelected(minutes),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: minutes == selected
                        ? tokens.raisedSurface
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: minutes == selected
                        ? [
                            BoxShadow(
                              color: tokens.shadowColor.withValues(
                                alpha: tokens.isDark ? .32 : .16,
                              ),
                              offset: const Offset(2, 2),
                              blurRadius: 5,
                            ),
                          ]
                        : const [],
                  ),
                  child: Text(
                    l10n.speedHistoryMinutesShort(minutes),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: minutes == selected
                          ? tokens.primaryAccent
                          : tokens.mutedForeground,
                      fontWeight: minutes == selected
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CompactMetric extends StatelessWidget {
  const _CompactMetric({
    required this.icon,
    required this.label,
    required this.value,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<NeoThemeTokens>()!;
    final color = accent ? tokens.primaryAccent : tokens.mutedForeground;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      decoration: BoxDecoration(
        color: tokens.recessedSurface.withValues(
          alpha: tokens.isDark ? .55 : .48,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: tokens.mutedForeground,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloaderRateRow extends StatelessWidget {
  const _DownloaderRateRow({
    required this.downloader,
    required this.reading,
    required this.frames,
    required this.start,
    required this.end,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final Downloader downloader;
  final SpeedReading? reading;
  final List<SpeedFrame> frames;
  final DateTime start;
  final DateTime end;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<NeoThemeTokens>()!;
    final l10n = AppLocalizations.of(context)!;
    final maxRate = frames.fold<int>(
      0,
      (value, frame) =>
          math.max(value, frame.readings[downloader.id]?.download ?? 0),
    );

    return Semantics(
      selected: selected,
      button: true,
      label:
          '${downloader.name}, ${reading == null ? l10n.speedHistoryUnavailable : _speed(reading!.download)}',
      child: Material(
        color: selected ? color.withValues(alpha: .10) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: ValueKey('speed-history-downloader-${downloader.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 30,
                  decoration: BoxDecoration(
                    color: reading == null
                        ? tokens.mutedForeground.withValues(alpha: .34)
                        : color,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        downloader.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        reading == null
                            ? l10n.speedHistoryUnavailable
                            : _speed(reading!.download),
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: reading == null
                              ? tokens.mutedForeground
                              : color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(
                  child: SizedBox(
                    width: 72,
                    height: 34,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: SpeedCurvePainter(
                          frames: frames,
                          start: start,
                          end: end,
                          ceiling: _niceCeiling(maxRate),
                          color: reading == null
                              ? tokens.mutedForeground.withValues(alpha: .35)
                              : color,
                          downloaderId: downloader.id,
                        ),
                      ),
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 7),
                  Icon(Icons.check_rounded, size: 18, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InspectionBubble extends StatelessWidget {
  const _InspectionBubble({required this.frame, required this.selected});

  final SpeedFrame frame;
  final Downloader? selected;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(frame.at),
      alwaysUse24HourFormat: true,
    );
    final selectedSpeed = selected == null
        ? null
        : frame.readings[selected!.id]?.download;
    return Container(
      key: const Key('speed-history-inspection'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tokens.raisedSurface.withValues(alpha: .94),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor.withValues(alpha: .18),
            offset: const Offset(2, 3),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$time  ${_speed(frame.download)}',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (selected != null)
            Text(
              '${selected!.name}  ${_speed(selectedSpeed)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: tokens.mutedForeground),
            ),
        ],
      ),
    );
  }
}

String _speed(int? speed) => speed == null ? '—' : formatSpeed(speed);

double _niceCeiling(int value) {
  if (value <= 1024) return 1024;
  final power = math.pow(10, (math.log(value) / math.ln10).floor()).toDouble();
  return [1.0, 2.0, 5.0, 10.0].firstWhere((number) => number * power >= value) *
      power;
}

/// Draws a filled total curve and an optional comparison curve. Missing or
/// stale samples form real gaps instead of falling to zero.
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
    this.fill = false,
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
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final chartRect = Rect.fromLTRB(
      8,
      fill ? 12 : 3,
      size.width - 8,
      size.height - (fill ? 27 : 3),
    );
    final durationMs = math.max(1, end.difference(start).inMilliseconds);
    double x(DateTime at) =>
        chartRect.left +
        at.difference(start).inMilliseconds / durationMs * chartRect.width;

    if (gridColor != null) {
      final gridPaint = Paint()
        ..color = gridColor!
        ..strokeWidth = 1;
      for (var index = 0; index < 3; index++) {
        final y = chartRect.top + chartRect.height * index / 2;
        canvas.drawLine(
          Offset(chartRect.left, y),
          Offset(chartRect.right, y),
          gridPaint,
        );
      }
    }

    List<List<Offset>> segmentsFor(String? id) {
      final segments = <List<Offset>>[];
      var current = <Offset>[];
      SpeedFrame? previous;
      for (final frame in frames) {
        final value = id == null
            ? frame.download
            : frame.readings[id]?.download;
        final interrupted = id == null
            ? frame.breaks.isNotEmpty
            : frame.breaks.contains(id);
        final staleGap =
            previous != null &&
            frame.at.difference(previous.at) > SpeedHistoryStore.freshness;
        if (value == null || interrupted || staleGap) {
          if (current.isNotEmpty) segments.add(current);
          current = <Offset>[];
        }
        if (value != null) {
          current.add(
            Offset(
              x(frame.at),
              chartRect.bottom -
                  (value / ceiling).clamp(0.0, 1.0) * chartRect.height,
            ),
          );
        }
        previous = frame;
      }
      if (current.isNotEmpty) segments.add(current);
      return segments;
    }

    void drawSeries(String? id, Color seriesColor, {required bool area}) {
      final strokePaint = Paint()
        ..color = seriesColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = area ? 2.5 : 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final points in segmentsFor(id)) {
        if (points.length == 1) {
          canvas.drawCircle(points.first, area ? 2.5 : 1.6, strokePaint);
          continue;
        }
        final path = _smoothPath(points);
        if (area) {
          final areaPath = Path.from(path)
            ..lineTo(points.last.dx, chartRect.bottom)
            ..lineTo(points.first.dx, chartRect.bottom)
            ..close();
          final fillPaint = Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                seriesColor.withValues(alpha: .24),
                seriesColor.withValues(alpha: .015),
              ],
            ).createShader(chartRect);
          canvas.drawPath(areaPath, fillPaint);
        }
        canvas.drawPath(path, strokePaint);
      }
    }

    drawSeries(downloaderId, color, area: fill && downloaderId == null);
    if (overlayId != null) {
      drawSeries(overlayId, overlayColor!, area: false);
    }
    if (cursor != null) {
      final cursorX = x(cursor!).clamp(chartRect.left, chartRect.right);
      canvas.drawLine(
        Offset(cursorX, chartRect.top),
        Offset(cursorX, chartRect.bottom),
        Paint()
          ..color = color.withValues(alpha: .42)
          ..strokeWidth = 1,
      );
    }
    canvas.restore();
  }

  Path _smoothPath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var index = 1; index < points.length; index++) {
      final previous = points[index - 1];
      final current = points[index];
      final midpoint = Offset(
        (previous.dx + current.dx) / 2,
        (previous.dy + current.dy) / 2,
      );
      path.quadraticBezierTo(
        previous.dx,
        previous.dy,
        midpoint.dx,
        midpoint.dy,
      );
      if (index == points.length - 1) {
        path.quadraticBezierTo(current.dx, current.dy, current.dx, current.dy);
      }
    }
    return path;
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
      cursor != oldDelegate.cursor ||
      fill != oldDelegate.fill;
}
