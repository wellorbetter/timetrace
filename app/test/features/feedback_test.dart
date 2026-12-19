import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/resume_strip.dart';
import 'package:timetrace_app/src/features/feedback/feedback.dart';
import 'package:timetrace_app/src/features/feedback/rating.dart';

void main() {
  final now = DateTime(2026, 5, 15, 14);
  test('helpful, pause, resume and cancel only the rated step', () {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    for (final name in ['A', 'B']) {
      final m = Moment.quick(
        now.add(Duration(minutes: b.steps.length)),
        project: name,
        note: 'draft',
      );
      b.put(m);
      b.steps[m.id] = FollowUp(
        m.id,
        'continue',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
    }
    final a = b.steps.values.first;
    rateReminder(b, a, Rating.helpful, now);
    expect(resumeProject(b, 'A', now), hasLength(1));
    expect(FollowUp.fromJson(a.toJson()).rating, Rating.helpful);
    rateReminder(b, a, Rating.irrelevant, now);
    expect(resumeProject(b, 'A', now), isEmpty);
    expect(
      resumeProject(b, 'A', now.add(const Duration(hours: 1))),
      hasLength(1),
    );
    a.later = null;
    expect(resumeProject(b, 'A', now), hasLength(1));
    a.share('preview', writable: false);
    rateReminder(b, a, Rating.stop, now);
    expect(a.pairing, isNull);
    expect(FollowUp.fromJson(a.toJson()).due(now), isFalse);
    expect(resumeProject(b, 'B', now), hasLength(1));
    expect(b.visible, hasLength(2));
  });
  test('existing steps do not need a rating', () {
    final old = FollowUp('source', 'continue', Trigger.project, now).toJson()
      ..remove('rating');
    expect(FollowUp.fromJson(old).rating, isNull);
  });
}
