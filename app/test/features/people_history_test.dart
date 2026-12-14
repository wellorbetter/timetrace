import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/people_history/people_history.dart';

void main() {
  testWidgets('人物簿保存原文、完成承诺和删除证据', (t) async {
    final v = PeopleVault(sqlite3.openInMemory());
    await t.pumpWidget(MaterialApp(home: PeopleHistory(v)));
    Future<void> press(String label) async {
      final item = find.text(label).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await press('新建人物');
    await t.enterText(find.byType(TextFormField).first, '模拟角色');
    await press('保存');
    expect(v.people(), hasLength(1));
    await press('手动记下');
    await t.enterText(find.byType(TextFormField).first, '记得带模拟票');
    await press('核对');
    expect(v.timeline(1), isEmpty);
    await t.enterText(find.byType(TextFormField).last, '看展');
    await press('确认保存');
    expect(v.timeline(1, pending: true).single['raw'], '记得带模拟票');
    await press('看展');
    await press('标记完成');
    expect(v.timeline(1, pending: true), isEmpty);
    await press('删除原文');
    await press('删除');
    expect(v.timeline(1), isEmpty);
  });
  testWidgets('确认自己的资料，两个同名人物和可撤销授权', (t) async {
    final v = PeopleVault(sqlite3.openInMemory());
    v.person('角色', relation: '队友');
    v.person('角色', relation: '同学');
    await t.pumpWidget(MaterialApp(home: PeopleHistory(v)));
    await t.tap(find.text('角色 #2'));
    await t.pumpAndSettle();
    expect(find.text('同学'), findsOneWidget);
    await t.tap(find.text('我的资料'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).last, '计划看展');
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(v.settings['goals'], '计划看展');
    expect(v.settings['enabled'], 0);
    for (final expected in [1, 0]) {
      await t.tap(find.text('允许本机助手和查询 Skill 读取'));
      await t.pumpAndSettle();
      expect(v.settings['enabled'], expected);
    }
  });
}
