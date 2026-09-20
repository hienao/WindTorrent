import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/core/extensions/l10n_extensions.dart';
import 'package:windwalker/core/theme/app_theme.dart';
import 'package:windwalker/core/theme/neo_components.dart';
import 'package:windwalker/core/theme/neo_theme_extension.dart';
import 'package:windwalker/core/utils/responsive_layout.dart';
import 'package:windwalker/features/downloaders/presentation/controllers/downloader_controller.dart';
import 'package:windwalker/features/realtime/presentation/controllers/realtime_sync_controller.dart';
import 'package:windwalker/features/tasks/presentation/controllers/task_controller.dart';
import 'package:windwalker/features/tasks/presentation/controllers/task_domain_store.dart';
import 'package:windwalker/features/tasks/presentation/widgets/delete_task_dialog.dart';
import 'package:windwalker/features/tasks/presentation/widgets/task_batch_action_bar.dart';
import 'package:windwalker/l10n/app_localizations.dart';
import 'package:windwalker/models/download_task.dart';
import 'package:windwalker/models/task_batch.dart';
import 'package:windwalker/services/analytics_service.dart';

class TasksPage extends StatefulWidget {
  final String? downloaderId;
  final DownloaderType? downloaderType;
  final bool showBackButton;
  final bool showRefreshButton;
  final String? titleOverride;

  const TasksPage({
    super.key,
    this.downloaderId,
    this.downloaderType,
    this.showBackButton = true,
    this.showRefreshButton = true,
    this.titleOverride,
  });

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  final TextEditingController _searchController = TextEditingController();
  final Set<TaskRef> _selectedTasks = <TaskRef>{};
  TaskStatus? _activeStatus;
  bool _selectionMode = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadTasks();
      _trackTaskListViewed();
    });
  }

  Future<void> _trackTaskListViewed() async {
    final id = widget.downloaderId;
    if (id == null || id.isEmpty || !mounted) return;
    final store = context.read<TaskDomainStore>();
    final downloaderController = context.read<DownloaderController>();
    final downloader = downloaderController.getDownloader(id);
    if (downloader == null) return;

    final tasks = store.tasksForDownloader(id);
    final activeCount = tasks
        .where(
          (t) =>
              t.status == TaskStatus.downloading ||
              t.status == TaskStatus.waiting,
        )
        .length;

    await AnalyticsService.instance.track(
      'task_list_viewed',
      params: <String, Object>{
        'downloader_type': downloader.type.name,
        'task_count': tasks.length,
        'active_count': activeCount,
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTasks() async {
    final id = widget.downloaderId;
    if (id == null || id.isEmpty || !mounted) return;

    // 触发该下载器的全局立即刷新，任务列表由共享快照回写
    await context.read<RealtimeSyncController>().refreshNow(downloaderId: id);
  }

  TaskRef _taskRef(DownloadTask task) =>
      TaskRef(downloaderId: task.downloaderId, taskId: task.id);

  void _clearSelection() {
    _selectedTasks.clear();
    _selectionMode = false;
  }

  void _toggleTaskSelection(DownloadTask task) {
    setState(() {
      final ref = _taskRef(task);
      if (!_selectedTasks.add(ref)) {
        _selectedTasks.remove(ref);
      }
      _selectionMode = _selectedTasks.isNotEmpty;
    });
  }

  void _selectAllVisible(List<DownloadTask> tasks) {
    setState(() {
      final visible = tasks.map(_taskRef).toSet();
      if (visible.every(_selectedTasks.contains)) {
        _selectedTasks.removeAll(visible);
      } else {
        _selectedTasks.addAll(visible);
      }
      _selectionMode = _selectedTasks.isNotEmpty;
    });
  }

  List<DownloadTask> _selectedFrom(List<DownloadTask> tasks) =>
      tasks.where((task) => _selectedTasks.contains(_taskRef(task))).toList();

  Future<void> _executeBatchAction(
    TaskBatchAction action, {
    bool deleteFiles = false,
  }) async {
    final result = await context.read<TaskController>().executeBatchAction(
      action,
      Set<TaskRef>.from(_selectedTasks),
      context.read<DownloaderController>(),
      deleteFiles: deleteFiles,
    );
    if (!mounted) return;

    setState(() {
      _selectedTasks
        ..removeAll(result.succeeded)
        ..removeAll(result.skipped)
        ..retainAll(result.failed);
      _selectionMode = _selectedTasks.isNotEmpty;
    });
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n.batchActionResult(
            result.successCount,
            result.failureCount,
            result.skippedCount,
          ),
        ),
      ),
    );
  }

  Future<void> _confirmBatchDelete(int taskCount, bool allowDeleteFiles) async {
    final deleteFiles = await showDeleteTaskDialog(
      context,
      taskCount: taskCount,
      allowDeleteFiles: allowDeleteFiles,
    );
    if (deleteFiles != null && mounted) {
      await _executeBatchAction(
        TaskBatchAction.remove,
        deleteFiles: deleteFiles,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;
    final downloader = context.watch<DownloaderController>().getDownloader(
      widget.downloaderId ?? '',
    );
    final title =
        widget.titleOverride ?? widget.downloaderType?.label ?? l10n.taskList;

    return Scaffold(
      backgroundColor: tokens.baseBackground,
      bottomNavigationBar: _selectionMode
          ? Consumer<TaskDomainStore>(
              builder: (context, store, _) {
                final selected = _selectedFrom(
                  store.tasksForDownloader(widget.downloaderId ?? ''),
                );
                final pauseCount = selected
                    .where(
                      (task) =>
                          task.status == TaskStatus.downloading ||
                          task.status == TaskStatus.waiting,
                    )
                    .length;
                final resumeCount = selected
                    .where((task) => task.status == TaskStatus.paused)
                    .length;
                return TaskBatchActionBar(
                  pauseCount: pauseCount,
                  resumeCount: resumeCount,
                  deleteCount: selected.length,
                  busy: context.watch<TaskController>().isActionInProgress,
                  onPause: () => _executeBatchAction(TaskBatchAction.pause),
                  onResume: () => _executeBatchAction(TaskBatchAction.resume),
                  onDelete: () => _confirmBatchDelete(
                    selected.length,
                    downloader != null &&
                        downloader.type != DownloaderType.aria2,
                  ),
                );
              },
            )
          : null,
      body: Consumer<TaskDomainStore>(
        builder: (context, store, _) {
          final taskController = context.watch<TaskController>();
          final tasks = _filterTasks(
            store.tasksForDownloader(widget.downloaderId ?? ''),
            _searchController.text,
          );
          final isLoading = taskController.isLoadingDownloader(
            widget.downloaderId ?? '',
          );
          final padding = ResponsiveLayout.getPadding(context);
          final horizontalPadding = EdgeInsets.symmetric(
            horizontal: padding.horizontal / 2,
          );

          return RefreshIndicator(
            onRefresh: _loadTasks,
            child: ListView(
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top,
                bottom: padding.bottom,
              ),
              children: [
                NeoPageHeader(
                  title: _selectionMode
                      ? l10n.selectedTasks(_selectedTasks.length)
                      : title,
                  subtitle: _selectionMode
                      ? l10n.selectAllVisible
                      : downloader == null
                      ? l10n.taskList
                      : '${downloader.name} · ${downloader.host}:${downloader.port}',
                  onBack: widget.showBackButton && !_selectionMode
                      ? () => context.pop()
                      : null,
                  trailing: _selectionMode
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NeoHeaderAction(
                              tooltip: l10n.selectAllVisible,
                              icon: Icons.done_all_rounded,
                              onPressed: () => _selectAllVisible(tasks),
                            ),
                            NeoHeaderAction(
                              tooltip: l10n.cancel,
                              icon: Icons.close_rounded,
                              onPressed: () => setState(_clearSelection),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NeoHeaderAction(
                              tooltip: l10n.manageTasks,
                              icon: Icons.checklist_rounded,
                              onPressed: tasks.isEmpty
                                  ? null
                                  : () => setState(() {
                                      _selectionMode = true;
                                    }),
                            ),
                            if (widget.showRefreshButton)
                              NeoHeaderAction(
                                tooltip: l10n.refresh,
                                icon: Icons.refresh_rounded,
                                onPressed: _loadTasks,
                              ),
                          ],
                        ),
                ),
                if (downloader != null)
                  Padding(
                    padding: horizontalPadding.add(
                      const EdgeInsets.only(bottom: 12),
                    ),
                    child: NeoStatusHeroCard(
                      icon: _iconForDownloaderType(downloader.type),
                      title: downloader.name,
                      subtitle: '${downloader.host}:${downloader.port}',
                      leadingMeta: downloader.type.label,
                      trailingMeta: '${tasks.length}',
                    ),
                  ),
                Padding(
                  padding: horizontalPadding.add(
                    const EdgeInsets.only(top: 4, bottom: 12),
                  ),
                  child: NeoInputShell(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(_clearSelection),
                      decoration: InputDecoration(
                        hintText: l10n.searchTasks,
                        prefixIcon: const Icon(Icons.search),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                NeoFilterStrip<TaskStatus?>(
                  selectedValue: _activeStatus,
                  options: _taskStatusOptions(l10n),
                  onSelected: (status) => setState(() {
                    _activeStatus = status;
                    _clearSelection();
                  }),
                ),
                const SizedBox(height: 16),
                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 96),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (tasks.isEmpty)
                  Padding(
                    padding: horizontalPadding,
                    child: NeoEmptyState(
                      icon: Icons.download_done_rounded,
                      title: l10n.noTasks,
                      subtitle: l10n.searchTasks,
                    ),
                  )
                else
                  Padding(
                    padding: horizontalPadding,
                    child: Column(
                      children: [
                        for (final task in tasks)
                          _TaskTile(
                            task: task,
                            downloaderId: widget.downloaderId ?? '',
                            selectionMode: _selectionMode,
                            selected: _selectedTasks.contains(_taskRef(task)),
                            onToggleSelection: () => _toggleTaskSelection(task),
                            onPause: () =>
                                taskController.pauseTaskForDownloader(
                                  task.id,
                                  widget.downloaderId ?? '',
                                  context.read<DownloaderController>(),
                                ),
                            onResume: () =>
                                taskController.resumeTaskForDownloader(
                                  task.id,
                                  widget.downloaderId ?? '',
                                  context.read<DownloaderController>(),
                                ),
                            onDelete: () async {
                              final downloaderController = context
                                  .read<DownloaderController>();
                              final deleteFiles = await showDeleteTaskDialog(
                                context,
                                allowDeleteFiles:
                                    downloader != null &&
                                    downloader.type != DownloaderType.aria2,
                              );
                              if (deleteFiles != null) {
                                await taskController.removeTaskForDownloader(
                                  task.id,
                                  widget.downloaderId ?? '',
                                  downloaderController,
                                  deleteFiles: deleteFiles,
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<DownloadTask> _filterTasks(List<DownloadTask> source, String q) {
    var out = _activeStatus == null
        ? source
        : source.where((e) => e.status == _activeStatus).toList();
    final query = q.trim().toLowerCase();
    if (query.isNotEmpty) {
      out = out.where((e) => e.name.toLowerCase().contains(query)).toList();
    }
    return out;
  }
}

List<NeoChoiceOption<TaskStatus?>> _taskStatusOptions(AppLocalizations l10n) {
  return [
    NeoChoiceOption<TaskStatus?>(
      value: null,
      label: l10n.all,
      icon: Icons.tune_rounded,
    ),
    NeoChoiceOption<TaskStatus?>(
      value: TaskStatus.downloading,
      label: l10n.downloadingTab,
      icon: Icons.download_rounded,
    ),
    NeoChoiceOption<TaskStatus?>(
      value: TaskStatus.waiting,
      label: l10n.waiting,
      icon: Icons.more_horiz_rounded,
    ),
    NeoChoiceOption<TaskStatus?>(
      value: TaskStatus.paused,
      label: l10n.paused,
      icon: Icons.pause_rounded,
    ),
    NeoChoiceOption<TaskStatus?>(
      value: TaskStatus.seeding,
      label: l10n.seeding,
      icon: Icons.upload_rounded,
    ),
    NeoChoiceOption<TaskStatus?>(
      value: TaskStatus.completed,
      label: l10n.completedTab,
      icon: Icons.check_rounded,
    ),
    NeoChoiceOption<TaskStatus?>(
      value: TaskStatus.error,
      label: l10n.error,
      icon: Icons.priority_high_rounded,
    ),
  ];
}

IconData _iconForDownloaderType(DownloaderType type) {
  switch (type) {
    case DownloaderType.aria2:
      return Icons.hub_rounded;
    case DownloaderType.qbittorrent:
      return Icons.cloud_queue_rounded;
    case DownloaderType.transmission:
      return Icons.router_rounded;
  }
}

class _TaskStatusVisual {
  final Color foreground;
  final Color background;
  final IconData icon;

  const _TaskStatusVisual({
    required this.foreground,
    required this.background,
    required this.icon,
  });
}

_TaskStatusVisual _visualForTaskStatus(TaskStatus status) {
  switch (status) {
    case TaskStatus.downloading:
      return _TaskStatusVisual(
        foreground: AppColors.warning,
        background: AppColors.warning.withValues(alpha: 0.16),
        icon: Icons.download_rounded,
      );
    case TaskStatus.waiting:
      return _TaskStatusVisual(
        foreground: AppColors.warning,
        background: AppColors.warning.withValues(alpha: 0.16),
        icon: Icons.more_horiz_rounded,
      );
    case TaskStatus.paused:
      return _TaskStatusVisual(
        foreground: AppColors.offline,
        background: AppColors.offline.withValues(alpha: 0.16),
        icon: Icons.pause_rounded,
      );
    case TaskStatus.seeding:
      return _TaskStatusVisual(
        foreground: AppColors.success,
        background: AppColors.success.withValues(alpha: 0.16),
        icon: Icons.upload_rounded,
      );
    case TaskStatus.completed:
      return _TaskStatusVisual(
        foreground: AppColors.success,
        background: AppColors.success.withValues(alpha: 0.16),
        icon: Icons.check_rounded,
      );
    case TaskStatus.error:
      return _TaskStatusVisual(
        foreground: AppColors.error,
        background: AppColors.error.withValues(alpha: 0.16),
        icon: Icons.priority_high_rounded,
      );
    case TaskStatus.removed:
    case TaskStatus.unknown:
      return _TaskStatusVisual(
        foreground: AppColors.offline,
        background: AppColors.offline.withValues(alpha: 0.16),
        icon: Icons.help_outline_rounded,
      );
  }
}

class _TaskTile extends StatelessWidget {
  final DownloadTask task;
  final String downloaderId;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onToggleSelection;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onDelete;

  const _TaskTile({
    required this.task,
    required this.downloaderId,
    required this.selectionMode,
    required this.selected,
    required this.onToggleSelection,
    required this.onPause,
    required this.onResume,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final visual = _visualForTaskStatus(task.status);

    return GestureDetector(
      key: ValueKey('task-card-$downloaderId-${task.id}'),
      onLongPress: onToggleSelection,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(
          children: [
            NeoStatusHeroCard(
              icon: visual.icon,
              leading: selectionMode
                  ? Checkbox(
                      key: ValueKey('task-selection-$downloaderId-${task.id}'),
                      value: selected,
                      onChanged: (_) => onToggleSelection(),
                    )
                  : null,
              iconColor: visual.foreground,
              title: task.name,
              subtitle: task.savePath,
              badge: NeoBadge(
                label: task.status.localizedLabel(context),
                backgroundColor: visual.background,
                foregroundColor: visual.foreground,
              ),
              progress: task.progress,
              leadingMeta:
                  '${(task.progress * 100).toStringAsFixed(1)}% · ${task.formattedSize}',
              trailingMeta: _taskSpeedMeta(task),
              onTap: selectionMode
                  ? onToggleSelection
                  : () {
                      final encodedName = Uri.encodeComponent(task.name);
                      context.push(
                        '/tasks/detail/${task.id}?downloaderId=$downloaderId&taskName=$encodedName',
                      );
                    },
            ),
            if (!selectionMode) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: NeoButton.secondary(
                      onPressed:
                          task.status == TaskStatus.downloading ||
                              task.status == TaskStatus.waiting
                          ? onPause
                          : null,
                      label: Text(l10n.pause),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: NeoButton.secondary(
                      onPressed: task.status == TaskStatus.paused
                          ? onResume
                          : null,
                      label: Text(l10n.resume),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: NeoButton.secondary(
                      onPressed: onDelete,
                      label: Text(l10n.delete),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 任务列表项的速度摘要：下载/上传，速度为 0 时隐藏。
String _taskSpeedMeta(DownloadTask task) {
  final dl = task.downloadSpeed;
  final ul = task.uploadSpeed;
  if (dl == 0 && ul == 0) return '--';
  final parts = <String>[];
  if (dl > 0) parts.add('↓${task.formattedSpeed}');
  if (ul > 0) parts.add('↑${task.formattedUploadSpeed}');
  return parts.join('  ');
}
