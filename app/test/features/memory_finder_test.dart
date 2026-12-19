import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory_questions/memory_questions.dart';
import 'package:timetrace_app/src/features/memory_finder/memory_finder.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';

void main() {
  final t = DateTime(2030, 1, 10, 10);
  test('跨人按线索找回，只展示当前记录与本人待办，按约定排序', () {
    final v = PeopleVault(sqlite3.openInMemory());
    addTearDown(v.close);
    final a = v.person('甲'), b = v.person('乙');
    SourceText s(String q) => SourceText(q, 'Mock', t, q);
    v.save(a, s('周五展览'), '周五看展', task: true);
    v.save(a, s('周日看展带票'), '去看展', replaces: 1, task: true, due: t);
    v.save(
      b,
      s('下午取件'),
      '取件',
      task: true,
      due: t.add(const Duration(hours: 4)),
    );
    v.save(b, s('看展计划'), '查看工作计划', work: true, task: true);
    v.save(b, s('对方拿票'), '票', owner: Responsibility.other);
    expect(findMemories(v, '周末看展要带什么？', work: false).single['id'], 2);
    expect(findMemories(v, '看展', work: true).single['id'], 4);
    expect(findMemories(v, '', work: false, agenda: true).map((r) => r['id']), [
      2,
      3,
    ]);
    v.finish(2);
    expect(findMemories(v, '待办', work: false).single['id'], 3);
    v.forget(2);
    expect(findMemories(v, '看展', work: false), isEmpty);
  });
  testWidgets('问记忆直接展开证据，手动切换工作范围', (tester) async {
    final root = Directory.systemTemp.createTempSync('demo');
    addTearDown(() => root.deleteSync(recursive: true));
    final book = ProjectBook(File('${root.path}/sample.json'));
    addTearDown(book.dispose);
    final v = PeopleVault(sqlite3.open('${root.path}/people.sqlite'));
    final id = v.person('示例');
    v.save(id, SourceText('a', 'Mock', t, '看展带两张票'), '展览');
    v.save(id, SourceText('b', 'Mock', t, '看展日期'), '模拟工作', work: true);
    v.close();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AskButton(book))));
    await tester.tap(find.text('问记忆'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '看展');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('模拟工作'), findsNothing);
    await tester.tap(find.textContaining('示例 · 展览'));
    await tester.pumpAndSettle();
    expect(find.text('看展带两张票'), findsOneWidget);
    await tester.tap(find.text('工作'));
    await tester.pumpAndSettle();
    expect(find.textContaining('模拟工作'), findsOneWidget);
    expect(find.text('看展带两张票'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
