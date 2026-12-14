import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/daily_review/daily_review.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test('local opt-in, late entry, skip across restart and local midnight', () {
    final at = DateTime(2026, 1, 31, 21);
    expect(const ReviewTime().due(at), isFalse);
    const enabled = ReviewTime(minutes: 1260);
    expect(enabled.due(at.subtract(const Duration(minutes: 1))), isFalse);
    expect(enabled.due(at), isTrue);
    expect(enabled.due(at.add(const Duration(hours: 2))), isTrue);
    final skipped = ReviewTime(minutes: 1200, handled: dayKey(at));
    expect(skipped.due(at), isFalse);
    expect(skipped.nextChange(at), DateTime(2026, 2, 1));
    expect(skipped.due(DateTime(2026, 2, 1, 20)), isTrue);
  });
  testWidgets(
    'the review works with no aggregate service and does not create a diary entry on open',
    (t) async {
      final day = DateTime(2026, 5, 1, 21);
      final book = ProjectBook(null)..put(Moment.quick(day, note: 'Offline'));
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            daySummaryProvider(
              day,
            ).overrideWith((ref) => Future.error(StateError('offline'))),
            projectBookProvider.overrideWithValue(book),
          ],
          child: MaterialApp(home: Scaffold(body: DailyReview(day))),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Offline'), findsOneWidget);
      expect(find.textContaining('统计暂不可用'), findsOneWidget);
      expect(book.links, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      book.dispose();
    },
  );
}
