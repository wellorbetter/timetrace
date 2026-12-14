import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/memory_import/memory_import.dart';
import 'package:timetrace_app/src/features/local_jev/local_jev.dart';
import 'package:timetrace_app/src/features/memory_inbox/memory_inbox.dart';

void main() {
  final at = DateTime(2030, 3, 5, 8);
  SourceText src(String s) => SourceText(s, 'Mock', at, s);
  test('手选收件箱不进入查询，重启、确认、纠正、取消和丢弃', () {
    final root = Directory.systemTemp.createTempSync('inbox');
    addTearDown(() => root.deleteSync(recursive: true));
    PeopleVault open() => PeopleVault(sqlite3.open('${root.path}/vault'));
    final first = open();
    MemoryInbox(first).keep(src('记得带票'), true);
    first.close();
    final v = open();
    addTearDown(v.close);
    final inbox = MemoryInbox(v);
    expect(inbox.saved(false), isEmpty);
    final item = MemoryInbox.source(inbox.saved(true).single);
    v.allowQueries(true);
    expect(v.db.select('SELECT * FROM recall_agenda'), isEmpty);
    final p = v.person('示例');
    v.save(p, item, '票', work: true, owner: Responsibility.self, due: at);
    expect(inbox.saved(true), isEmpty);
    expect(
      v.timeline(p, pending: true).single['due'],
      at.millisecondsSinceEpoch,
    );
    v.setAction(1, Responsibility.other, null);
    expect(v.timeline(p, pending: true), isEmpty);
    expect(v.workReview(at).single['section'], '等待对方');
    v.save(
      p,
      src('取消了'),
      '取消',
      replaces: 1,
      work: true,
      owner: Responsibility.cancelled,
    );
    expect(v.workReview(at).single['section'], '已取消');
    expect(v.timeline(p, pending: true), isEmpty);
    inbox.keep(src('材料'), false);
    inbox.discard('材料');
    expect(inbox.saved(false), isEmpty);
  });
  test('导入产生建议，确认前不会催办，撤销移除索引和建议', () {
    final v = PeopleVault(sqlite3.openInMemory());
    addTearDown(v.close);
    final b = ImportBook(v), inbox = MemoryInbox(v);
    b.commit(0, [src('我答应周六还书'), src('我会带票')]);
    expect(inbox.imported(false).length, 2);
    expect(v.timeline(0, pending: true), isEmpty);
    v.setAction(1, Responsibility.self, at);
    expect(v.timeline(0, pending: true).single['id'], 1);
    expect(inbox.imported(false).length, 1);
    b.undo(b.batches.single.batch);
    expect(inbox.imported(false), isEmpty);
    expect(v.timeline(0), isEmpty);
  });
  test('离线区分取消、对方和明确承诺', () {
    expect(LocalJev.offline(src('不用提醒我还书了')).owner, Responsibility.cancelled);
    expect(LocalJev.offline(src('她答应帮我拿票')).owner, Responsibility.other);
    expect(LocalJev.offline(src('我答应周六还书')).owner, Responsibility.self);
  });
  test('模拟本机模型优先使用提取和更正指引，不能把对方识别为本人待办', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      final data = jsonDecode(await utf8.decoder.bind(req).join());
      final String system = data['messages'][0]['content'];
      expect(system, contains('记忆提取器'));
      expect(system, contains('改期'));
      req.response.write(
        jsonEncode({
          'message': {
            'content': jsonEncode({
              'owner': 'other',
              'action': 'remind',
              'summary': '示例',
              'due': '',
            }),
          },
        }),
      );
      await req.response.close();
    });
    final c = (await LocalJev(
      port: server.port,
      readAsset: (path) => File(path).readAsString(),
    ).judge(src('我会交给同伴'), model: true))!;
    expect(c.fromModel, isTrue);
    expect(c.owner, Responsibility.other);
    expect(c.action, Suggestion.record);
  });
}
