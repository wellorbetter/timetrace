import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';

void main() {
  test(
    'only confirmed live steps survive restart and snooze, never a removed source',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notes.json');
      final now = DateTime.utc(2026, 1, 1);
      final m = Moment(
        now,
        now.add(const Duration(minutes: 1)),
        'Editor',
        'Album',
        'Test',
      );
      final b = ProjectBook(file)..put(m);
      final step = FollowUp(
        m.id,
        'Check',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
      expect(b.eligible(step, now), isFalse);
      b.steps[m.id] = step;
      b.save();
      final reloaded = ProjectBook(file);
      final next = reloaded.steps[m.id]!;
      expect(next.id, step.id);
      next.later = now.add(const Duration(hours: 1));
      expect(reloaded.eligible(next, now), isFalse);
      expect(reloaded.eligible(next, next.later!), isTrue);
      expect(reloaded.eligible(next, next.until), isFalse);
      for (final state in [FollowStatus.done, FollowStatus.cancelled]) {
        next.status = state;
        expect(reloaded.eligible(next, next.later!), isFalse);
      }
      next.status = FollowStatus.active;
      reloaded.forget(m.id);
      expect(ProjectBook(file).steps, isEmpty);
    },
  );
}
