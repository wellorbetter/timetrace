import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/bridge/accounting.dart';
import 'package:timetrace_app/src/features/browsing/models/feed_fragment.dart';
import 'package:timetrace_app/src/features/feed/domain/activity_run.dart';
import 'package:timetrace_app/src/features/feed/presentation/feed_screen.dart';
import 'package:timetrace_app/src/features/feed/providers/feed_preferences_provider.dart';

void main() {
  final base = DateTime(2026, 5, 3, 10).toUtc();
  DateTime at(int seconds) => base.add(Duration(seconds: seconds));
  FeedFragment activity(
    int start,
    int end, {
    AccountingStateDto state = AccountingStateDto.active,
    String app = 'Editor',
    String window = 'Document',
    String? page,
  }) => FeedFragment(
    originalStartUtc: at(start),
    originalEndUtc: at(end),
    visibleStartUtc: at(start),
    visibleEndUtc: at(end),
    state: state,
    appId: app,
    windowId: window,
    pageId: page,
  );

  testWidgets('adjacent evidence keeps clipped source times after reopening', (
    tester,
  ) async {
    final rows = [activity(40, 90), activity(0, 40)];
    final run = ActivityRun.inBucket(rows, at(5), at(80)).single;
    expect(run.duration, const Duration(seconds: 75));
    expect(run.intervals, [
      (start: at(5), end: at(40)),
      (start: at(40), end: at(80)),
    ]);
    expect(
      ActivityRun.inBucket(
        rows.reversed.toList(),
        at(5),
        at(80),
      ).single.intervals,
      run.intervals,
    );
    await tester.pumpWidget(MaterialApp(home: ActivityRunDetails(run)));
    expect(find.text('10:00:05 – 10:00:40'), findsOneWidget);
    expect(find.text('10:00:40 – 10:01:20'), findsOneWidget);
  });

  test('a short filtered gap is never counted or joined', () {
    final rows = [activity(0, 30), activity(31, 60)];
    final runs = ActivityRun.inBucket(rows, at(0), at(60));
    expect(runs.map((r) => r.duration.inSeconds), [29, 30]);
  });

  test('window, page and application changes split adjacent activity', () {
    final runs = ActivityRun.inBucket(
      [
        activity(0, 10),
        activity(10, 20, window: 'Other'),
        activity(20, 30, window: 'Other', page: 'Next'),
        activity(30, 40, app: 'Viewer', window: 'Other', page: 'Next'),
      ],
      at(0),
      at(40),
    );
    expect(runs, hasLength(4));
  });

  test('breaks stay separate and private rows never expose identity', () {
    for (final state in AccountingStateDto.values.where(
      (s) => s != AccountingStateDto.active,
    )) {
      final runs = ActivityRun.inBucket(
        [activity(0, 30), activity(30, 50, state: state), activity(50, 60)],
        at(0),
        at(60),
      );
      expect(runs, hasLength(3));
      expect(runs[1].fragment.state, state);
      if (state == AccountingStateDto.privacyExcluded) {
        expect(runs[1].fragment.appDisplayName, isNull);
        expect(runs[1].fragment.windowDisplayName, isNull);
      }
    }
  });

  test('a seven minute bucket ends at local midnight, then starts afresh', () {
    final start = floorFeedBucketLocal(DateTime(2026, 5, 3, 23, 59), 7);
    const size = Duration(minutes: 7);
    final next = endOfFeedBucket(start, size);
    expect(next, DateTime(2026, 5, 4));
    expect(endOfFeedBucket(next, size), DateTime(2026, 5, 4, 0, 7));
  });
}
