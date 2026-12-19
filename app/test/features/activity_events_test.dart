import 'package:flutter/material.dart';
import 'package:timetrace_app/src/features/activity_events/activity_events.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/bridge/accounting.dart';
import 'package:timetrace_app/src/features/browsing/models/feed_fragment.dart';

FeedFragment sample(
  int start, {
  String app = 'Editor',
  String title = 'Test',
  AccountingStateDto state = AccountingStateDto.active,
}) {
  final a = DateTime(2026, 5, 7, 10, start).toUtc(),
      b = a.add(const Duration(minutes: 5));
  return FeedFragment(
    originalStartUtc: a,
    originalEndUtc: b,
    visibleStartUtc: a,
    visibleEndUtc: b,
    state: state,
    appId: app,
    windowId: title,
  );
}

void main() {
  test(
    'group only adjacent approved apps, never bridge privacy or a different date',
    () {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      for (final a in ['Editor', 'Reader']) {
        b.aliases.add((app: a, alias: 'Test', project: 'Album'));
      }
      final events = eventCandidates(b, [
        sample(0),
        sample(5, app: 'Reader'),
        sample(10, state: AccountingStateDto.privacyExcluded),
        sample(15),
      ]);
      expect(events.map((e) => e.rows.length), [2, 1]);
      expect(events.first.project, 'Album');
      expect(events.first.joins(events.last), isFalse);
      expect(eventCandidates(b, [sample(835), sample(840)]), hasLength(2));
      final item = events.first.save(b, 'Review');
      expect(b.sources[item.id]!.map((e) => e.app), ['Editor', 'Reader']);
      expect(eventCandidates(b, [sample(0)]), isEmpty);
      b.forget(item.id);
      expect(b.sources, isEmpty);
    },
  );
  testWidgets('split, merge, undo and confirm preserve provenance', (t) async {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    final items = eventCandidates(b, [sample(0), sample(5)]);
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: EventEditor(b, items))),
    );
    Future<void> tap(String text) async {
      await t.tap(find.text(text).first);
      await t.pumpAndSettle();
    }

    await tap('按时段拆分');
    expect(items, hasLength(2));
    await tap('与前一段合并');
    expect(items, hasLength(1));
    await tap('撤销调整');
    expect(items, hasLength(2));
    expect(b.moments, isEmpty);
    await tap('确认记录');
    expect(b.visible, hasLength(1));
  });
}
