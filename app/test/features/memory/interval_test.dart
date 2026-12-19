import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/bridge/accounting.dart';
import 'package:timetrace_app/src/features/browsing/models/feed_fragment.dart';
import 'package:timetrace_app/src/features/feed/domain/activity_run.dart';
import 'package:timetrace_app/src/features/memory/moment_editor.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  final day = DateTime.utc(2031, 5, 24, 10);
  DateTime at(int n) => day.add(Duration(minutes: n));
  ActivityRun run(int from, int to, {String app = 'Editor'}) =>
      ActivityRun.inBucket(
        [
          FeedFragment(
            originalStartUtc: at(5),
            originalEndUtc: at(45),
            visibleStartUtc: at(5),
            visibleEndUtc: at(45),
            state: AccountingStateDto.active,
            appId: app,
            windowId: 'Mock file',
          ),
        ],
        at(from),
        at(to),
      ).single;
  Future<void> mount(WidgetTester t, ProjectBook b, ActivityRun r) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [projectBookProvider.overrideWithValue(b)],
        child: MaterialApp(home: Scaffold(body: NoteAction(r))),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('stored project survives restart and clipping', (t) async {
    final root = Directory.systemTemp.createTempSync('fixture-');
    addTearDown(() => root.deleteSync(recursive: true));
    final f = File('${root.path}/book.json');
    final b = ProjectBook(f);
    b.put(Moment(at(5), at(45), 'Editor', 'Demo', 'Mock plan'));
    b.dispose();
    final reopened = ProjectBook(f);
    await mount(t, reopened, run(0, 60));
    expect(find.textContaining('Mock plan'), findsOneWidget);
    await mount(t, reopened, run(15, 30));
    expect(find.textContaining('Mock plan'), findsOneWidget);
    await t.tap(find.textContaining('Mock plan'));
    await t.pumpAndSettle();
    expect(find.text('Mock plan'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, 'Updated');
    await t.tap(find.text('保存在本机'));
    await t.pumpAndSettle();
    final original = reopened.moments.values.single;
    expect(original.project, 'Updated');
    expect(original.start, at(5));
    expect(original.end, at(45));
    await t.pumpWidget(const SizedBox());
    reopened.dispose();
  });
  testWidgets('exclude only a matching app and contained interval', (t) async {
    final b = ProjectBook(null);
    b.put(Moment(at(5), at(45), 'Editor', 'Demo', 'Mock plan', excluded: true));
    await mount(t, b, run(0, 60, app: 'Calendar'));
    expect(find.text('已排除 · 修改'), findsNothing);
    await mount(t, b, run(0, 15));
    expect(find.text('已排除 · 修改'), findsOneWidget);
    expect(find.textContaining('Mock plan'), findsNothing);
    expect(b.visible, isEmpty);
    await t.pumpWidget(const SizedBox());
    b.dispose();
  });
  testWidgets('two saved intervals in a wider bucket remain distinct', (
    t,
  ) async {
    final b = ProjectBook(null);
    b.put(Moment(at(5), at(15), 'Editor', 'A', 'First'));
    b.put(Moment(at(15), at(30), 'Editor', 'B', 'Second'));
    await mount(t, b, run(0, 60));
    expect(find.textContaining('First'), findsOneWidget);
    expect(find.textContaining('Second'), findsOneWidget);
    expect(b.visible.length, 2);
    expect(find.text('标注项目'), findsOneWidget);
    await t.tap(find.text('标注项目'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Third');
    await t.tap(find.text('保存在本机'));
    await t.pumpAndSettle();
    final third = b.visible.singleWhere((item) => item.project == 'Third');
    expect(third.start, at(30));
    expect(third.end, at(45));
    expect(b.visible.length, 3);
    await t.pumpWidget(const SizedBox());
    b.dispose();
  });
}
