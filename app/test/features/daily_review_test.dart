import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/daily_review/daily_review.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

import 'package:timetrace_app/src/core/preferences/ui_preferences_controller.dart';
import 'package:timetrace_app/src/features/browsing/providers/accounting_snapshot_provider.dart';
import 'package:timetrace_app/src/features/browsing/providers/diary_generation_provider.dart';
import 'package:timetrace_app/src/features/browsing/data/diary_candidate_repository.dart';
import 'package:timetrace_app/src/features/browsing/domain/diary_candidate.dart';
import '../ui_preferences_store_test.dart' show MemoryPreferencesBackend;

class _Drafts implements DiaryCandidateRepository {
  final written = <DiaryCandidate>[];
  @override
  Future<CandidateLoad> load() async => CandidateLoad([]);
  @override
  Future<void> put(DiaryCandidate candidate) async => written.add(candidate);
}

void main() {
  testWidgets(
    'opt-in persists, skip survives restart and the following day creates only a local candidate on confirmation',
    (t) async {
      final storage = MemoryPreferencesBackend();
      final drafts = _Drafts();
      final book = ProjectBook(null);
      addTearDown(book.dispose);
      var now = DateTime(2026, 5, 7, 21);
      Future<void> mount() async {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              uiPreferencesBackendProvider.overrideWithValue(storage),
              diaryCandidateRepositoryProvider.overrideWithValue(drafts),
              projectBookProvider.overrideWithValue(book),
              browsingClockProvider.overrideWithValue(() => now),
              daySummaryProvider(
                now,
              ).overrideWith((ref) async => 'App summary'),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    const DailyInvitation(),
                    Consumer(
                      builder: (context, ref, _) => TextButton(
                        onPressed: () => openDailyReview(context, ref),
                        child: const Text('Open'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await mount();
      expect(find.text('回顾今天'), findsNothing);
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      await t.tap(find.text('每日邀请我回顾'));
      await t.pumpAndSettle();
      await t.tap(find.text('关闭'));
      await t.pumpAndSettle();
      await mount();
      expect(find.text('回顾今天'), findsOneWidget);
      await t.tap(find.text('回顾今天'));
      await t.pumpAndSettle();
      await t.tap(find.text('关闭'));
      await t.pumpAndSettle();
      expect(find.text('回顾今天'), findsOneWidget);
      await t.tap(find.byTooltip('今天跳过'));
      await t.pumpAndSettle();
      await mount();
      expect(find.text('回顾今天'), findsNothing);
      now = DateTime(2026, 5, 8, 21, 30);
      final note = Moment.quick(now, note: 'Daily note');
      book.put(note);
      await mount();
      await t.tap(find.text('回顾今天'));
      await t.pumpAndSettle();
      expect(drafts.written, isEmpty);
      expect(find.text('Daily note'), findsOneWidget);
      await t.tap(find.text('保留为日记候选'));
      await t.pumpAndSettle();
      expect(drafts.written.single.source, DiaryCandidateSource.local);
      expect(drafts.written.single.content, contains('Daily note'));
      expect(book.links[drafts.written.single.id], [note.id]);
      await mount();
      expect(find.text('回顾今天'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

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
            uiPreferencesBackendProvider.overrideWithValue(
              MemoryPreferencesBackend(),
            ),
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
