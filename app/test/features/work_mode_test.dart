import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/work_mode/work_mode.dart';
import 'package:timetrace_app/src/features/memory_import/memory_import.dart';

void main() {
  testWidgets('工作项目只在开关打开后允许提醒，生活跟进保持', (t) async {
    final root = Directory.systemTemp.createTempSync('fake-mode');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/notes.json');
    final book = ProjectBook(file);
    final now = DateTime.utc(2032, 3, 1);
    FollowUp add(String name, int n) {
      final m = Moment.quick(
        now.add(Duration(minutes: n)),
        project: name,
        note: '虚构',
      );
      book.put(m);
      return book.steps[m.id] = FollowUp(
        m.id,
        '核对',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
    }

    final work = add('模拟计划', 1), personal = add('模拟生活', 2);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: WorkModeButton(book))));
    await t.tap(find.text('工作模式 · 关'));
    await t.pumpAndSettle();
    await t.tap(find.text('模拟计划'));
    await t.pumpAndSettle();
    expect(book.eligible(work, now), isFalse);
    expect(book.eligible(personal, now), isTrue);
    await t.tap(find.text('允许工作提醒'));
    await t.pumpAndSettle();
    expect(book.eligible(work, now), isTrue);
    final fresh = ProjectBook(file);
    expect(fresh.workMode, isTrue);
    expect(fresh.workProjects, contains('模拟计划'));
    fresh.dispose();
    await t.tap(find.text('允许工作提醒'));
    await t.pumpAndSettle();
    expect(book.mayPrompt(work), isFalse);
    expect(book.mayPrompt(personal), isTrue);
    expect(File('${root.path}/work-mode.enabled').existsSync(), isFalse);
    await t.pumpWidget(const SizedBox.shrink());
    book.dispose();
  });
  test('同一个人可以有两类记录；工作小结保留较早未完成项，支持转类、改期和撤销', () {
    final v = PeopleVault(sqlite3.openInMemory());
    addTearDown(v.close);
    final now = DateTime(2030, 3, 14, 12);
    final p = v.person('角色');
    SourceText msg(String id, [int days = 0]) =>
        SourceText(id, '模拟', now.subtract(Duration(days: days)), '正文 $id');
    v.save(p, msg('life'), '模拟生活');
    v.save(p, msg('old', 12), '旧工作', work: true, task: true);
    final old = v.timeline(p, work: true).single['id'];
    expect(v.workReview(now).single['id'], old);
    expect(
      () => v.save(p, msg('cross'), '跨组替代', replaces: old),
      throwsStateError,
    );
    v.save(p, msg('new'), '更新工作', work: true, task: true, replaces: old);
    expect(v.workReview(now).single['summary'], '更新工作');
    final id = v.workReview(now).single['id'];
    v.finish(id);
    expect(v.workReview(now).single['section'], '已完成');
    v.setWork(id, false);
    expect(v.workReview(now), isEmpty);
    expect(v.timeline(p, work: false), hasLength(2));
    final imports = ImportBook(v);
    imports.commit(p, [msg('import')], work: true);
    expect(v.workReview(now).single['section'], '进展记录');
    imports.undo(imports.batches.single.batch);
    expect(v.workReview(now), isEmpty);
  });
}
