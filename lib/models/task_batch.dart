import 'package:flutter/foundation.dart';

enum TaskBatchAction { pause, resume, remove }

@immutable
class TaskRef {
  const TaskRef({required this.downloaderId, required this.taskId});

  final String downloaderId;
  final String taskId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskRef &&
          downloaderId == other.downloaderId &&
          taskId == other.taskId;

  @override
  int get hashCode => Object.hash(downloaderId, taskId);
}

@immutable
class TaskBatchActionResult {
  const TaskBatchActionResult({
    required this.succeeded,
    required this.failed,
    required this.skipped,
  });

  final Set<TaskRef> succeeded;
  final Set<TaskRef> failed;
  final Set<TaskRef> skipped;

  int get successCount => succeeded.length;
  int get failureCount => failed.length;
  int get skippedCount => skipped.length;
}
