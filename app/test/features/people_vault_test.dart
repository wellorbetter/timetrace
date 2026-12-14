import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';

void main() {
  late PeopleVault v;
  late int p;
  SourceText src(String key) =>
      SourceText(key, 'Demo', DateTime.utc(2030), '周五去天文馆取票');
  setUp(() {
    v = PeopleVault(sqlite3.openInMemory());
    p = v.person('小蓝', alias: '蓝', relation: '队友');
  });
  tearDown(() => v.close());
  test('同名分开，原文短词及索引，重复帧和删除', () {
    final q = v.person('小蓝');
    expect(v.people('小蓝'), hasLength(2));
    expect(v.people('蓝').single['id'], p);
    expect(v.save(p, src('a'), '看星星'), isTrue);
    expect(v.save(q, src('a'), '重复来源'), isFalse);
    expect(v.timeline(q), isEmpty);
    for (final word in ['取票', '天文馆', '看星星']) {
      expect(v.timeline(p, query: word), hasLength(1));
    }
    expect(v.timeline(p, query: '" OR *'), isEmpty);
    v.removePerson(p);
    expect(v.db.select("SELECT * FROM words"), isEmpty);
  });
  test('改期和完成，删除新记录不会恢复旧承诺', () {
    v.save(p, src('a'), '周五', task: true);
    final id = v.timeline(p).single['id'];
    v.save(
      p,
      SourceText('b', 'Demo', DateTime.utc(2030, 1, 2), '改到周日'),
      '周日',
      task: true,
      replaces: id,
    );
    expect(v.timeline(p), hasLength(2));
    final now = v.timeline(p, pending: true).single;
    expect(now['summary'], '周日');
    expect(now['replaces'], id);
    v.finish(now['id']);
    expect(v.timeline(p, pending: true), isEmpty);
    v.forget(now['id']);
    expect(v.timeline(p, history: false), isEmpty);
    expect(v.timeline(p).single['historical'], 1);
    expect(v.db.select('SELECT * FROM revisions'), isEmpty);
  });
  test('不能替换他人记录，授权视图即时生效', () {
    v.save(p, src('a'), '待定');
    final other = v.person('合成角色');
    expect(
      () => v.save(other, src('b'), '无关', replaces: v.timeline(p).single['id']),
      throwsStateError,
    );
    expect(v.contains('b'), isFalse);
    for (final enabled in [false, true, false]) {
      v.allowQueries(enabled);
      expect(v.db.select('SELECT * FROM recall_events').isNotEmpty, enabled);
      expect(v.db.select('SELECT * FROM recall_people').isNotEmpty, enabled);
    }
  });
}
