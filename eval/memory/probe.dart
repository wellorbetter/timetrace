// Copied into an isolated Flutter application by run.py.
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/local_jev/local_jev.dart';
import 'package:timetrace_app/src/features/memory_import/memory_import.dart';
import 'package:timetrace_app/src/features/memory_inbox/memory_inbox.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

import 'paired/lib/agent_harness/agent_harness.dart';
import 'paired/lib/people_recall/people_recall.dart';
import 'paired/lib/agent_policy/agenda.dart';

final now = DateTime(2030, 1, 10, 10);
Future<String> assistantAsset(String path) =>
    File('test/paired/$path').readAsString();
Future<String> traceAsset(String path) => File(path).readAsString();

PeopleVault seed(File file) {
  final v = PeopleVault(sqlite3.open(file.path));
  final p = v.person('小蓝', relation: '同学');
  final q = v.person('示例乙');
  v.person('小青', relation: '同学');
  v.person('小青', relation: '同行');
  v.allowQueries(true);
  v.describe('模拟画像', '模拟目标');
  SourceText s(int i, String raw) => SourceText(
    'sample-$i',
    'Mock',
    now.subtract(Duration(minutes: 40 - i)),
    raw,
  );
  v.save(p, s(1, '周五看展'), '周五的旧票', task: true);
  v.save(p, s(2, '改到周日，记得带两张票。'), '周日看展带两张票', task: true, replaces: 1);
  v.save(
    q,
    s(3, '工作原始材料'),
    '中午交样',
    work: true,
    task: true,
    due: now.add(const Duration(hours: 2)),
  );
  v.save(
    q,
    s(4, '下月事项'),
    '下月整理相册',
    work: true,
    task: true,
    due: now.add(const Duration(days: 31)),
  );
  v.save(q, s(5, '对方帮忙'), '对方取件', owner: Responsibility.other);
  return v;
}

Future<String> probe(Map c, Directory dir, bool live) async {
  final String id = c['id'], input = c['input'];
  final file = File('${dir.path}/test.sqlite');
  final v = seed(file);
  final book = ProjectBook(File('${dir.path}/book.json'));
  final recall = PeopleRecall(file);
  final agent = AgentHarness(
    recall,
    planner: LocalPlanner(readAsset: assistantAsset),
  );
  try {
    switch (c['type']) {
      case 'recall':
        if (c['first'] != null) await agent.answer(c['first'], now: now);
        return await agent.answer(
              input,
              now: now.add(Duration(minutes: c['delay'] ?? 0)),
            ) ??
            'CHAT';
      case 'route':
        final plan = await agent.planner.plan(input);
        return plan?.tool.name ?? 'NO_MODEL_RESULT';
      case 'extract':
        final candidate = await LocalJev(readAsset: traceAsset)
            .judge(SourceText('item', 'Mock', now, input), model: live);
        if (live && candidate?.fromModel != true) return 'NO_MODEL_RESULT';
        return '${candidate?.action.name}/${candidate?.owner.name}';
      case 'agenda':
        if (id != 'off') book.setWorkMode(true);
        if (['personal', 'cancelled', 'other-owner'].contains(id)) {
          book.setWorkMode(false);
          v.allowPersonalNudges(true);
        }
        if (id == 'after-done') v.finish(3);
        if (id == 'cancelled') v.setAction(2, Responsibility.cancelled, null);
        if (id == 'other-owner') v.setAction(2, Responsibility.other, null);
        if (id == 'withdraw') v.allowQueries(false);
        final at = id == 'quiet' ? DateTime(2030, 1, 10, 23) : now;
        return Agenda(file)
                .next(at, work: id != 'no-grant', personal: true)
                ?.message ??
            'NONE';
      case 'protocol':
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        var verified = false;
        v.allowPlanning(true);
        server.listen((req) async {
          final body = await utf8.decoder.bind(req).join();
          final messages = jsonDecode(body)['messages'];
          final String system = messages[0]['content'];
          verified =
              req.uri.path == '/api/chat' &&
              messages.length == 2 &&
              messages[1]['content'] == input &&
              system.contains('规划器') &&
              system.contains('工作范围') &&
              system.contains('review') &&
              !body.contains('工作原始材料') &&
              !body.contains('模拟目标');
          if (id == 'revoked') v.allowQueries(false);
          final reply = c['response'];
          req.response.write(
            jsonEncode({
              'message': {
                'content': reply is String ? reply : jsonEncode(reply),
              },
            }),
          );
          await req.response.close();
        });
        try {
          final mock = AgentHarness(
            recall,
            planner: LocalPlanner(port: server.port, readAsset: assistantAsset),
          );
          final out = await mock.answer(input, now: now);
          return verified ? (out ?? 'CHAT') : 'CONTRACT_FAILED';
        } finally {
          await server.close(force: true);
        }
      case 'lifecycle':
        final inbox = MemoryInbox(v);
        final note = SourceText('n', 'Mock', now, '我答应周六还书');
        if (id == 'saved') {
          inbox.keep(note, false);
          final second = PeopleVault(sqlite3.open(file.path));
          final kept =
              MemoryInbox(second).saved(false).single['raw'] == note.text;
          second.close();
          return kept ? 'restored' : 'missing';
        }
        if (id == 'deletion') {
          recall.answer('回忆 小蓝 待办', now: now);
          v.forget(2);
          return recall.answer('看原文', now: now)!.contains('没有这条记录')
              ? 'gone'
              : 'stale';
        }
        final batch = ImportBook(v);
        batch.commit(0, [note]);
        final key = inbox.imported(false).single['id'];
        if (id == 'unconfirmed')
          return v.timeline(0, pending: true).isEmpty
              ? 'not scheduled'
              : 'incorrect';
        v.setAction(key, Responsibility.self, now);
        if (id == 'approved')
          return v.timeline(0, pending: true).single['id'] == key
              ? 'scheduled'
              : 'missing';
        batch.undo(batch.batches.single.batch);
        return v.timeline(0).isEmpty && inbox.imported(false).isEmpty
            ? 'removed'
            : 'stale';
    }
    throw StateError('Unknown group');
  } finally {
    book.dispose();
    v.close();
  }
}

void main() {
  test('synthetic cross-application behavior', () async {
    final cases = jsonDecode(File('cases.json').readAsStringSync()) as List;
    final live = File('enable-local-model').existsSync();
    final results = File('results.jsonl').openWrite();
    for (final c in cases) {
      final dir = Directory.systemTemp.createTempSync('memory-case');
      try {
        final actual = await probe(c, dir, live);
        final exact = const {
          'extract',
          'route',
          'lifecycle',
        }.contains(c['type']);
        final missing = (c['expect'] as List).any(
          (s) => exact ? actual != s : !actual.contains(s),
        );
        final forbidden = (c['forbid'] as List).any((s) => actual.contains(s));
        results.writeln(
          jsonEncode({
            'id': c['id'],
            'type': c['type'],
            'result': forbidden
                ? 'forbidden'
                : missing
                ? 'missing'
                : 'pass',
          }),
        );
      } finally {
        dir.deleteSync(recursive: true);
      }
    }
    await results.close();
  }, timeout: const Timeout(Duration(minutes: 15)));
}
