import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/resume_strip.dart';

void main() {
  test(
    'returning to the same project derives one card, never other editors or stopped tasks',
    () {
      final now = DateTime.utc(2026, 4, 8);
      final m = Moment(
        now.subtract(const Duration(days: 2)),
        now.subtract(const Duration(days: 1)),
        'Editor',
        'Album',
        'Import',
      );
      final book = ProjectBook(null)..put(m);
      final step = FollowUp(
        m.id,
        'Check',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
      book.steps[m.id] = step;
      for (final p in ['Other', 'Editor', 'Album', 'Other', 'Album']) {
        expect(resumeProject(book, p, now), p == 'Album' ? [m] : []);
      }
      step.later = now.add(const Duration(hours: 1));
      expect(resumeProject(book, 'Album', now), isEmpty);
      expect(resumeProject(book, 'Album', step.later!), [m]);
      step.status = FollowStatus.done;
      expect(resumeProject(book, 'Album', step.later!), isEmpty);
    },
  );
}
