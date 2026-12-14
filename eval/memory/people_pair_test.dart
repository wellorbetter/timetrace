import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/screen_sources/screen_sources.dart';
import 'package:timetrace_app/src/features/local_jev/local_jev.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';

import 'package:timetrace_app/src/features/memory_import/memory_import.dart';

import 'paired/lib/people_recall/people_recall.dart';
import 'paired/lib/work_mode/work_mode.dart';

import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test('mobile handoff → local decision → timeline → contextual lookup → revocation', () async {
    final dir = Directory.systemTemp.createTempSync('fixture');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/demo.sqlite');
    final v = PeopleVault(sqlite3.open(file.path));
    addTearDown(v.close);
    final src = readShare(
      await File('../mobile/src/test/resources/fixture.json').readAsString(),
    );
    final proposed = (await LocalJev().judge(src))!;
    expect(proposed.action, Suggestion.update);
    final id = v.person('模拟甲', alias: '甲一', relation: '学员');
    v.person('模拟甲', alias: '甲二', relation: '搭档');
    v.save(
      id,
      SourceText('test', 'Mock', DateTime.utc(2029), '模拟参观定在周五'),
      '周五',
      task: true,
    );
    v.save(id, proposed.source, '周日带票', task: true, replaces: 1);
    v.describe('模拟资料', '参观');
    final agent = PeopleRecall(file);
    expect(agent.answer('回忆 模拟甲'), contains('授权'));
    v.allowQueries(true);
    expect(agent.answer('回忆 模拟甲'), contains('#2'));
    expect(agent.answer('#1'), contains('周日带票'));
    expect(agent.answer('那我还要带什么'), isNot(contains('周五')));
    final fresh = PeopleRecall(file);
    expect(fresh.answer('回忆 甲一 改期历史'), contains('已替代'));
    expect(fresh.answer('我的目标'), contains('参观'));
    v.finish(2);
    expect(fresh.answer('回忆 #1 待办'), contains('没有匹配'));
    final imports = ImportBook(v);
    imports.commit(0, [
      SourceText('init-test', '模拟手记', DateTime.utc(2030), '周日模拟展览'),
    ]);
    expect(fresh.answer('回忆 我的笔记 关键词 展览'), contains('周日模拟展览'));
    imports.undo(imports.batches.single.batch);
    expect(fresh.answer('回忆 我的笔记 关键词 展览'), contains('没有匹配'));
    final prefs = ProjectBook(File('${dir.path}/notes.json'));
    addTearDown(prefs.dispose);
    final mode = WorkMode(file);
    final clock = DateTime(2030, 1, 6, 10);
    v.save(
      id,
      SourceText('w', 'Mock', clock, '演示原文'),
      '校对样例',
      work: true,
      task: true,
    );
    final review = fresh.answer('工作小结', now: clock);
    expect(review, contains('校对样例'));
    expect(review, contains('模拟甲'));
    expect(review, isNot(contains('演示原文')));
    expect(fresh.answer('看原文', now: clock), contains('演示原文'));
    expect(fresh.answer('回忆 甲一', now: clock), isNot(contains('校对样例')));
    expect(mode.reminder(clock), isNull);
    prefs.setWorkMode(true);
    expect(mode.reminder(clock), contains('校对样例'));
    prefs.setWorkMode(false);
    expect(mode.reminder(clock), isNull);
    expect(mode.mayDeliver(startedWithWork: true), isFalse);
    expect(fresh.answer('工作小结', now: clock), contains('校对样例'));
    v.allowQueries(false);
    expect(fresh.answer('看原文', now: clock), contains('授权'));
    expect(fresh.answer('回忆 #1'), contains('授权'));
  });
}
