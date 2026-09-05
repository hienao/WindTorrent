import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/constants/app_constants.dart';
import 'package:windwalker/features/downloaders/presentation/controllers/downloader_controller.dart';
import 'package:windwalker/features/home/presentation/pages/data_tab.dart';
import 'package:windwalker/features/home/presentation/pages/management_tab.dart';
import 'package:windwalker/features/home/presentation/pages/profile_tab.dart';
import 'package:windwalker/features/home/presentation/pages/tasks_tab.dart';
import 'package:windwalker/features/home/presentation/widgets/neo_home_shell.dart';
import 'package:windwalker/features/onboarding/presentation/controllers/onboarding_controller.dart';
import 'package:windwalker/features/onboarding/presentation/widgets/onboarding_coachmark.dart';
import 'package:windwalker/features/realtime/presentation/controllers/realtime_sync_controller.dart';
import 'package:windwalker/features/update/presentation/controllers/update_controller.dart';
import 'package:windwalker/features/update/presentation/update_presentation_copy.dart';
import 'package:windwalker/l10n/app_localizations.dart';

class HomeTabContainer extends StatefulWidget {
  const HomeTabContainer({super.key, this.showOnboardingCoachmark = false});

  final bool showOnboardingCoachmark;

  @override
  State<HomeTabContainer> createState() => _HomeTabContainerState();
}

class _HomeTabContainerState extends State<HomeTabContainer> {
  late int _currentIndex;
  TaskStatus? _pendingTaskStatus;
  bool _showDownloaderCoachmark = false;
  bool _showAddTaskCoachmark = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.showOnboardingCoachmark ? 1 : 0;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final downloader = context.read<DownloaderController>();
      downloader.init();
      context.read<RealtimeSyncController>().start();
      await downloader.loadLocalDownloaders();
      if (!mounted) return;

      final onboarding = context.read<OnboardingController>();
      if (widget.showOnboardingCoachmark &&
          downloader.downloaders.isEmpty &&
          onboarding.shouldShowDownloaderCoachmark) {
        await onboarding.markDownloaderCoachmarkSeen();
        if (!mounted) return;
        setState(() => _showDownloaderCoachmark = true);
      }

      final update = context.read<UpdateController>();
      if (update.supportsUpdateChecks) {
        await update.runSilentCheck();
        if (!widget.showOnboardingCoachmark) {
          await _maybeShowUpdatePrompt();
        }
      }
    });
  }

  Future<void> _maybeShowUpdatePrompt() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;

    final update = context.read<UpdateController>();
    if (!update.shouldOfferUpdateDialog) return;

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(ctx)!.updateAvailableTitle),
        content: Text(
          UpdatePresentationCopy.availableMessage(
            l10n: AppLocalizations.of(ctx)!,
            source: update.updateSource,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocalizations.of(ctx)!.later),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              UpdatePresentationCopy.actionLabel(
                l10n: AppLocalizations.of(ctx)!,
                source: update.updateSource,
              ),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (go == true) {
      await update.openUpdatePage();
      return;
    }

    update.dismissCurrentVersion();
  }

  NeoHomeFabConfig? _fabConfigForIndex(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    switch (_currentIndex) {
      case 0:
        return NeoHomeFabConfig(
          tooltip: l10n.addTaskButton,
          icon: Icons.add_rounded,
          onPressed: () => unawaited(_openAddTask()),
        );
      case 1:
        return NeoHomeFabConfig(
          tooltip: l10n.addDownloader,
          icon: Icons.add_rounded,
          onPressed: () => unawaited(_openAddDownloader()),
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Stack(
      fit: StackFit.expand,
      children: [
        NeoHomeShell(
          selectedIndex: _currentIndex,
          onTabSelected: _selectTab,
          fabConfig: _fabConfigForIndex(context, l10n),
          tabs: [
            NeoHomeTabItem(
              icon: Icons.dashboard_outlined,
              selectedIcon: Icons.dashboard_rounded,
              label: l10n.data,
              semanticsLabel: l10n.data,
            ),
            NeoHomeTabItem(
              icon: Icons.storage_outlined,
              selectedIcon: Icons.storage_rounded,
              label: l10n.downloadersTab,
              semanticsLabel: l10n.downloadersTab,
            ),
            NeoHomeTabItem(
              icon: Icons.task_alt_outlined,
              selectedIcon: Icons.task_alt_rounded,
              label: l10n.taskList,
              semanticsLabel: l10n.taskList,
            ),
            NeoHomeTabItem(
              icon: Icons.person_outline,
              selectedIcon: Icons.person_rounded,
              label: l10n.my,
              semanticsLabel: l10n.my,
            ),
          ],
          children: [
            DataTab(
              onShowDownloaders: () => _selectTab(1),
              onShowTasks: (status) => setState(() {
                _pendingTaskStatus = status;
                _currentIndex = 2;
                _hideCoachmarks();
              }),
            ),
            const ManagementTab(),
            TasksTab(initialStatus: _pendingTaskStatus),
            const ProfileTab(),
          ],
        ),
        if (_showDownloaderCoachmark || _showAddTaskCoachmark)
          Positioned(
            key: ValueKey<String>(
              _showDownloaderCoachmark
                  ? 'downloader-coachmark'
                  : 'add-task-coachmark',
            ),
            left: 16,
            right: 16,
            bottom: MediaQuery.paddingOf(context).bottom + 116,
            child: OnboardingCoachmark(
              title: _showDownloaderCoachmark
                  ? l10n.downloaderCoachmarkTitle
                  : l10n.addTaskCoachmarkTitle,
              message: _showDownloaderCoachmark
                  ? l10n.downloaderCoachmarkMessage
                  : l10n.addTaskCoachmarkMessage,
              actionLabel: _showDownloaderCoachmark
                  ? l10n.downloaderCoachmarkAction
                  : l10n.addTaskCoachmarkAction,
              onAction: _showDownloaderCoachmark
                  ? () => unawaited(_openAddDownloader())
                  : () => unawaited(_openAddTask()),
              onDismiss: () => setState(_hideCoachmarks),
            ),
          ),
      ],
    );
  }

  void _selectTab(int value) {
    setState(() {
      if (value != 2) {
        _pendingTaskStatus = null;
      }
      _currentIndex = value;
      _hideCoachmarks();
    });
  }

  void _hideCoachmarks() {
    _showDownloaderCoachmark = false;
    _showAddTaskCoachmark = false;
  }

  Future<void> _openAddDownloader() async {
    final downloader = context.read<DownloaderController>();
    final wasEmpty = downloader.downloaders.isEmpty;
    final onboarding = context.read<OnboardingController>();
    if (wasEmpty) {
      onboarding.trackAddDownloaderClicked();
    }
    setState(_hideCoachmarks);

    await context.push('/downloaders/new');
    if (!mounted || !wasEmpty || downloader.downloaders.isEmpty) return;

    onboarding.trackFirstDownloaderAdded();
    if (!onboarding.shouldShowAddTaskCoachmark) return;
    await onboarding.markAddTaskCoachmarkSeen();
    if (!mounted) return;
    setState(() {
      _currentIndex = 0;
      _showAddTaskCoachmark = true;
    });
  }

  Future<void> _openAddTask() async {
    setState(_hideCoachmarks);
    await context.push(AppConstants.addTaskRoute);
  }
}
