import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/people_trail/people_trail.dart';

void main() {
  testWidgets(
    'Follow a revision and check source without mixing names or scopes',
    (tester) async {
      final v = PeopleVault(sqlite3.openInMemory());
      addTearDown(v.close);
      final p = v.person('角色甲', relation: '队友');
      SourceText src(int n) =>
          SourceText('test$n', '模拟手记', DateTime(2031, 3, n), '原文$n');
      v.save(p, src(1), '原约定');
      final first = v.timeline(p).single['id'];
      v.save(p, src(2), '已改期', replaces: first);
      v.save(p, src(3), '工作材料', work: true);
      v.save(v.person('角色甲'), src(4), '同名记录');
      Future<void> open(bool work) async {
        await tester.pumpWidget(
          MaterialApp(
            home: PeopleTrail(v, p, work: work, key: UniqueKey()),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open(false);
      expect(find.text('原文2'), findsOneWidget);
      expect(find.text('同名记录'), findsNothing);
      expect(find.text('工作材料'), findsNothing);
      await tester.tap(find.text('查看原约定'));
      await tester.pumpAndSettle();
      expect(find.text('原文1'), findsOneWidget);
      await tester.tap(find.text('查看变更'));
      await tester.pumpAndSettle();
      expect(find.text('原文2'), findsOneWidget);
      await open(true);
      expect(find.text('原文3'), findsOneWidget);
      v.forget(first);
      await open(false);
      expect(find.text('查看原约定'), findsNothing);
      v.removePerson(p);
      await open(false);
      expect(find.text('当前分区暂无事件'), findsOneWidget);
    },
  );
}
