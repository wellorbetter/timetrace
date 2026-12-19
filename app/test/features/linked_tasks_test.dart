import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/linked_tasks/linked_tasks.dart';
import 'package:timetrace_app/src/features/time_tools/providers/time_tools_provider.dart';
import 'package:timetrace_app/src/features/memory_questions/memory_questions.dart';
import 'time_tools/time_tools_state_test.dart' show MemoryTimeStore;

void main() {
  for (final action in ['task', 'step', 'delete']) {
    test('linked task synchronization: $action', () async {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      final store = MemoryTimeStore();
      final c = ProviderContainer(
        overrides: [
          projectBookProvider.overrideWithValue(b),
          timeToolsStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(c.dispose);
      c.read(linkedTasksProvider);
      final tools = c.read(timeToolsProvider.notifier);
      await tools.ensureLoaded();
      tools.addTask('Sketch');
      await tools.flush();
      final id = store.saved!.tasks.single.id;
      final now = DateTime(2026, 4, 15);
      final m = Moment.quick(now, note: 'Test', project: 'Album');
      b.put(m);
      final s =
          FollowUp(
              m.id,
              'Sketch',
              Trigger.project,
              now.add(const Duration(days: 1)),
            )
            ..taskId = id
            ..later = now.add(const Duration(hours: 1));
      b.steps[m.id] = FollowUp.fromJson(s.toJson());
      b.save();
      expect(b.eligible(b.steps[m.id]!, now), isFalse);
      expect(askBook(b, '下一步', now).single.text, 'Sketch');
      if (action == 'task') tools.toggleTask(id);
      if (action == 'step') {
        b.steps[m.id]!.status = FollowStatus.done;
        b.save();
      }
      if (action == 'delete') tools.deleteTask(id);
      await Future<void>.delayed(Duration.zero);
      await tools.flush();
      await Future<void>.delayed(Duration.zero);
      expect(b.steps[m.id]!.taskId, isNull);
      if (action == 'delete') {
        expect(b.steps[m.id]!.status, FollowStatus.active);
      } else {
        expect(b.steps[m.id]!.status, FollowStatus.done);
        expect(store.saved!.tasks.single.done, isTrue);
      }
      expect(b.visible, hasLength(1));
    });
  }
}
