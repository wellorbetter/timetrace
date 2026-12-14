import 'dart:convert';
import 'dart:io';
import 'package:timetrace_app/src/features/memory_import/memory_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';

void main() {
  test('独立只读进程查询真实结构的模拟人物簿，支持历史和撤权', () async {
    final root = await Directory.systemTemp.createTemp('mock-vault');
    addTearDown(() => root.delete(recursive: true));
    final dir = Directory('${root.path}/TimeTrace')..createSync();
    final db = PeopleVault(sqlite3.open('${dir.path}/people.sqlite'));
    addTearDown(db.close);
    Future<Map> ask(
      String op, {
      int? person,
      int? event,
      String query = '',
      bool history = false,
      int? before,
      String scope = "personal",
    }) async {
      final process = await Process.start(
        Platform.isWindows ? 'python' : 'python3',
        ['-X', 'utf8', '../skills/recall-people/scripts/recall.py'],
        environment: {'LOCALAPPDATA': root.path},
      );
      process.stdin.add(
        utf8.encode(
          jsonEncode({
            'op': op,
            'person': person,
            'event': event,
            'query': query,
            'history': history,
            'scope': scope,
            'before': ?before,
          }),
        ),
      );
      await process.stdin.close();
      final answer = await utf8.decoder.bind(process.stdout).join();
      expect(await process.exitCode, 0);
      return jsonDecode(answer);
    }

    final at = DateTime.utc(2030);
    final p = db.person('模拟甲', alias: '甲', note: '喜欢天文');
    final q = db.person('模拟甲');
    db.describe('学生', '学习天文');
    db.save(p, SourceText('a', 'Mock', at, '周五去天文馆'), '取票', task: true);
    db.save(
      p,
      SourceText('b', 'Mock', at.add(const Duration(days: 1)), '周日去天文馆取票'),
      '周日见',
      task: true,
      replaces: 1,
    );
    expect((await ask('context'))['error'], 'disabled');
    db.allowQueries(true);
    final imports = ImportBook(db);
    imports.commit(0, [SourceText('mock-import', '模拟笔记', at, '模拟长截图文字')]);
    final self = (await ask(
      'resolve_person',
      query: '我的笔记',
    ))['rows'].single['id'];
    expect(
      (await ask(
        'find_events',
        person: self,
        query: '长截图',
      ))['rows'].single['summary'],
      '模拟长截图文字',
    );
    imports.undo(imports.batches.single.batch);
    expect((await ask('find_events', person: self))['rows'], isEmpty);
    expect((await ask('context'))['rows'].single['goals'], '学习天文');
    expect((await ask('resolve_person', query: '模拟甲'))['rows'], hasLength(2));
    expect((await ask('resolve_person', query: '甲'))['rows'].single['id'], p);
    expect((await ask('profile', person: p))['rows'].single['note'], '喜欢天文');
    for (final word in ['取票', '天文馆']) {
      final result = (await ask(
        'find_events',
        query: word,
        person: p,
      ))['rows'].single;
      expect(result['summary'], '周日见');
      expect(result['replaces'], 1);
      expect(result.containsKey('raw'), false);
    }
    expect(
      (await ask(
        'find_events',
        person: p,
        history: true,
        before: at.millisecondsSinceEpoch + 1,
      ))['rows'].single['historical'],
      1,
    );
    expect((await ask('get_evidence', person: q, event: 2))['rows'], isEmpty);
    expect(
      (await ask('get_evidence', person: p, event: 2))['rows'].single['raw'],
      '周日去天文馆取票',
    );
    expect((await ask('open_commitments'))['rows'].single['person'], p);
    final cross = (await ask('search_events', query: '取票'))['rows'].single;
    expect(cross.containsKey('raw'), false);
    expect(cross['id'], 2);
    expect((await ask('search_events'))['error'], 'invalid_request');
    expect((await ask('list_commitments', person: p))['rows'], hasLength(1));
    db.finish(2);
    expect((await ask('open_commitments'))['rows'], isEmpty);
    expect((await ask('list_commitments', person: p))['rows'], isEmpty);
    expect(
      (await ask('DELETE FROM people', person: p))['error'],
      'invalid_request',
    );
    db.save(
      q,
      SourceText('mockwork', 'Mock', at, '虚构工作记录'),
      '模拟核对',
      work: true,
    );
    final workId = db.timeline(q, work: true).single['id'];
    expect((await ask('find_events', person: q))['rows'], isEmpty);
    expect(
      (await ask('get_evidence', person: q, event: workId))['rows'],
      isEmpty,
    );
    expect(
      (await ask('find_events', person: q, scope: 'work'))['rows'].single['id'],
      workId,
    );
    expect(
      (await ask(
        'get_evidence',
        person: q,
        event: workId,
        scope: 'work',
      ))['rows'].single['raw'],
      '虚构工作记录',
    );
    db.allowQueries(false);
    expect(
      (await ask('get_evidence', person: p, event: 2))['error'],
      'disabled',
    );
    expect(db.timeline(p), hasLength(2));
  });
}
