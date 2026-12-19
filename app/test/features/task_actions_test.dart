import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/task_actions/task_actions.dart';
import 'package:timetrace_app/src/features/time_tools/providers/time_tools_provider.dart';
import 'time_tools/time_tools_state_test.dart' show MemoryTimeStore;

void main() {
  Future<void> setup(WidgetTester t, MemoryTimeStore store) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [timeToolsStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: Scaffold(body: TaskAction('初稿'))),
      ),
    );
  }

  Future<void> tap(WidgetTester t, String name) async {
    await t.tap(find.text(name));
    await t.pumpAndSettle();
  }

  testWidgets('cancel, edit and confirm, prevent duplicates', (t) async {
    final store = MemoryTimeStore();
    await setup(t, store);
    await tap(t, '加入本机任务');
    await tap(t, '取消');
    expect(store.saved, isNull);
    for (int i = 0; i < 2; i++) {
      await tap(t, '加入本机任务');
      await t.enterText(find.byType(TextFormField), '  复核  ');
      await t.pump();
      await tap(t, '确认添加');
      expect(store.saved!.tasks.single.text, '复核');
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
    }
    expect(store.writes, hasLength(1));
    expect(find.text('加入本机任务'), findsOneWidget);
  });
  for (final read in [true, false]) {
    testWidgets('storage failure gives accurate result (read failure: $read)', (
      t,
    ) async {
      final store = MemoryTimeStore()
        ..failRead = read
        ..failWrite = !read;
      await setup(t, store);
      await tap(t, '加入本机任务');
      await tap(t, '确认添加');
      expect(store.saved, isNull);
      expect(find.textContaining(read ? '暂不可用' : '暂未保存'), findsOneWidget);
    });
  }
}
