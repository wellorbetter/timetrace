import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../memory/project_book.dart';
import '../memory/follow_up.dart';
import '../time_tools/providers/time_tools_provider.dart';

final linkedTasksProvider = Provider<void>((ref) {
  final book = ref.watch(projectBookProvider);
  void sync() {
    if (!book.steps.values.any((s) => s.taskId != null)) return;
    scheduleMicrotask(() {
      if (!ref.mounted) return;
      final state = ref.read(timeToolsProvider);
      if (!state.canEdit || state.dirty) return;
      var changed = false;
      for (final step in book.steps.values.where((s) => s.taskId != null)) {
        final task = state.data.tasks
            .where((t) => t.id == step.taskId)
            .firstOrNull;
        if (task != null && step.status != FollowStatus.cancelled) {
          if (!task.done) {
            if (step.status == FollowStatus.done) {
              ref.read(timeToolsProvider.notifier).toggleTask(task.id);
            }
            continue;
          }
          step.status = FollowStatus.done;
        }
        step.taskId = null;
        changed = true;
      }
      if (changed) book.save();
    });
  }

  book.addListener(sync);
  ref.onDispose(() => book.removeListener(sync));
  ref.listen(timeToolsProvider, (_, next) {
    if (next.canEdit && !next.dirty) sync();
  });
  sync();
});
