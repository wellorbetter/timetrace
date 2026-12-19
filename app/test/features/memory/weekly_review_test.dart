import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/weekly_review/weekly_review.dart';

void main() {
  test(
    'seven local dates, latest explicit decision and eligible next steps only',
    () {
      final now = DateTime(2026, 5, 7, 12);
      final book = ProjectBook(null);
      addTearDown(book.dispose);
      book.put(
        Moment.quick(
          DateTime(2026, 4, 30, 23, 59),
          project: 'Old',
          note: 'Old',
        ),
      );
      final first = Moment.quick(
        DateTime(2026, 5, 1),
        project: 'Album',
        note: 'Map',
        decision: true,
      );
      final next = Moment.quick(
        DateTime(2026, 5, 5),
        project: 'Album',
        note: 'Import',
        decision: true,
      );
      book.put(first);
      book.put(next);
      book.put(
        Moment.quick(DateTime(2026, 5, 7, 10), project: 'Album', note: 'Tests'),
      );
      book.put(
        Moment(
          DateTime(2026, 5, 6, 10),
          DateTime(2026, 5, 6, 11),
          'Editor',
          'Hidden',
          'Hidden',
          excluded: true,
        ),
      );
      final a = FollowUp(
        first.id,
        'Map',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
      final b = FollowUp(
        next.id,
        'Check',
        Trigger.project,
        now.add(const Duration(days: 2)),
      );
      book.steps[first.id] = a;
      book.steps[next.id] = b;
      ProjectWeek group() => ProjectWeek.recent(book, now).single;
      expect(group().moments, hasLength(3));
      expect(group().decision, next);
      for (final state in [FollowStatus.done, FollowStatus.cancelled]) {
        a.status = state;
        expect(group().next, [b]);
      }
      b.later = now.add(const Duration(hours: 1));
      expect(group().next, isEmpty);
      b.later = null;
      b.until = now;
      expect(group().next, isEmpty);
      book.put(Moment.quick(next.start, project: 'Another', note: 'Change'));
      expect(ProjectWeek.recent(book, now).first.decision, first);
      book.forget(first.id);
      expect(ProjectWeek.recent(book, now).first.decision, isNull);
    },
  );
  testWidgets(
    'weekly view reads local evidence and refreshes when a source is deleted',
    (t) async {
      final book = ProjectBook(null);
      final note = Moment.quick(
        DateTime.now(),
        project: 'Album',
        note: 'Import',
        decision: true,
      );
      book.put(note);
      book.onProgress = (_) =>
          fail('read-only review cannot trigger processing');
      await t.pumpWidget(MaterialApp(home: WeeklyReview(book)));
      expect(find.text('最近决定 · Import'), findsOneWidget);
      await t.tap(find.text('查看 1 条来源'));
      await t.pumpAndSettle();
      expect(find.text('Import'), findsOneWidget);
      book.forget(note.id);
      await t.pumpAndSettle();
      expect(find.textContaining('近七天还没有'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      book.dispose();
    },
  );
}
