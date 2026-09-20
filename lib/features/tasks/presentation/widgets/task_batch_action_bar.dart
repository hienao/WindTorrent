import 'package:flutter/material.dart';
import 'package:windwalker/core/theme/neo_components.dart';
import 'package:windwalker/l10n/app_localizations.dart';

class TaskBatchActionBar extends StatelessWidget {
  const TaskBatchActionBar({
    super.key,
    required this.pauseCount,
    required this.resumeCount,
    required this.deleteCount,
    required this.busy,
    required this.onPause,
    required this.onResume,
    required this.onDelete,
  });

  final int pauseCount;
  final int resumeCount;
  final int deleteCount;
  final bool busy;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NeoActionBar(
      child: Row(
        children: [
          Expanded(
            child: _BatchActionButton(
              key: const ValueKey('batch-pause'),
              icon: Icons.pause_rounded,
              label: '${l10n.pause} ($pauseCount)',
              onPressed: busy || pauseCount == 0 ? null : onPause,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _BatchActionButton(
              key: const ValueKey('batch-resume'),
              icon: Icons.play_arrow_rounded,
              label: '${l10n.resume} ($resumeCount)',
              onPressed: busy || resumeCount == 0 ? null : onResume,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _BatchActionButton(
              key: const ValueKey('batch-delete'),
              icon: Icons.delete_outline_rounded,
              label: '${l10n.delete} ($deleteCount)',
              destructive: true,
              onPressed: busy || deleteCount == 0 ? null : onDelete,
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchActionButton extends StatelessWidget {
  const _BatchActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        backgroundColor: destructive ? colorScheme.error : null,
        foregroundColor: destructive ? colorScheme.onError : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 19),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
