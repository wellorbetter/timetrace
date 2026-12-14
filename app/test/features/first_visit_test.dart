import 'package:flutter/material.dart';
import 'package:timetrace_app/src/features/first_visit/first_visit.dart';
import 'package:timetrace_app/src/features/memory/moment_editor.dart';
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
    'only visible active unmarked periods are offered without retaining titles',
    () {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      expect(
        activitySeed(b, sample(0, state: AccountingStateDto.privacyExcluded)),
        isNull,
      );
      final m = activitySeed(b, sample(0))!;
      expect(m.app, 'Editor');
      expect(m.note, isEmpty);
      expect(m.decision, isFalse);
      expect(b.visible, isEmpty);
      b.put(m);
      expect(activitySeed(b, sample(1)), isNull);
    },
  );
  testWidgets('cancel leaves the book empty', (t) async {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => editMoment(c, b, activitySeed(b, sample(0))!),
            child: const Text('开始'),
          ),
        ),
      ),
    );
    await t.tap(find.text('开始'));
    await t.pumpAndSettle();
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(b.visible, isEmpty);
  });
}
