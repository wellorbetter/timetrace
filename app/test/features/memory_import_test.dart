import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/memory_import/memory_import.dart';
import 'package:timetrace_app/src/features/local_jev/local_jev.dart';

void main() {
  final now = DateTime.utc(2032);
  Uint8List bytes(String s) => utf8.encode(s);
  late PeopleVault v;
  setUp(() => v = PeopleVault(sqlite3.openInMemory()));
  tearDown(() => v.close());

  test('三星文字按内容去重，换行、文件名和导入时间不改变身份', () {
    const note = '模拟笔记\n参观天文馆';
    final wide = Uint8List.fromList([
      255,
      254,
      for (final c in note.codeUnits) ...[c & 255, c >> 8],
    ]);
    final a = parseExport(ExportKind.notes, wide, now).single;
    final b = parseExport(
      ExportKind.notes,
      bytes('\uFEFF模拟笔记\r\n参观天文馆'),
      DateTime.utc(2034),
    ).single;
    expect(a.text, note);
    expect(a.key, b.key);
    expect(a.app, contains('导入时间'));
    final book = ImportBook(v);
    expect(book.commit(0, [a, b]), 1);
    expect(book.commit(0, [b]), 0);
    expect(book.batches, hasLength(1));
    expect(v.people('我的笔记').single['id'], 0);
    expect(v.timeline(0, query: '天文馆'), hasLength(1));
    expect(v.timeline(0, query: '参观'), hasLength(1));
    expect(v.settings['enabled'], 0);
  });
  test('单个会话保留发言人、消息时间与富文本，不读取附件', () {
    final data = {
      'id': 20,
      'messages': [
        {
          'type': 'message',
          'id': 1,
          'date_unixtime': '1893456000',
          'from': '模拟甲',
          'text': [
            '带',
            {'type': 'bold', 'text': '展票'},
          ],
        },
        {
          'type': 'message',
          'id': 2,
          'date_unixtime': '1893456001',
          'text': '',
          'file': 'unused',
        },
        {
          'type': 'service',
          'id': 3,
          'date_unixtime': '1893456002',
          'text': '非聊天内容',
        },
      ],
    };
    final msg = parseExport(
      ExportKind.telegram,
      bytes(jsonEncode(data)),
      now,
    ).single;
    expect(msg.at, DateTime.utc(2030));
    expect(msg.text, '模拟甲 · 带展票');
    expect(
      parseExport(ExportKind.telegram, bytes('{"chats":[]}'), now),
      isEmpty,
    );
  });
  test('WhatsApp 两种日期前缀保留换行，不推测年月日顺序', () {
    final items = parseExport(
      ExportKind.whatsapp,
      bytes('1/2/30, 9:05 AM - 甲: 模拟记录\n补充\n[2030-02-01, 16:00:03] 乙: 模拟回答'),
      now,
    ).toList();
    expect(items, hasLength(2));
    expect(items.first.text, endsWith('\n补充'));
    expect(items.last.at, now);
    expect(parseExport(ExportKind.whatsapp, bytes('不是会话导出'), now), isEmpty);
  });
  test('长图交接预览后归档，撤销只清理该批次及索引', () async {
    final p = v.person('模拟乙');
    v.save(p, SourceText('manual', '模拟输入', now, '手记'), '保留');
    final msg = parseExport(
      ExportKind.handoff,
      bytes(
        jsonEncode({
          'id': 'mock-long',
          'at': now.millisecondsSinceEpoch,
          'text': '模拟起点\n好的\n改到周日\n好的',
          'version': 1,
        }),
      ),
      now,
    ).single;
    expect((await LocalJev().judge(msg))!.action, Suggestion.update);
    expect(v.contains(msg.key), false);
    final bk = ImportBook(v);
    expect(bk.commit(p, [msg]), 1);
    final stamp = bk.batches.single.batch;
    expect(v.timeline(p, query: '改到周日').single['raw'], msg.text);
    expect(v.timeline(p, pending: true), isEmpty);
    bk.commit(p, parseExport(ExportKind.notes, bytes('另一批'), now));
    bk.undo(stamp);
    expect(v.timeline(p, query: '改到周日'), isEmpty);
    expect(
      v.db.select("SELECT rowid FROM words WHERE words MATCH '改到周日'"),
      isEmpty,
    );
    expect(v.timeline(p), hasLength(2));
    expect(bk.batches.single.count, 1);
  });
  test('异常单条不会让同一批的一部分入库', () {
    final book = ImportBook(v);
    expect(
      () => book.commit(0, [
        SourceText('item-1', 'Demo', now, '模拟'),
        SourceText('item-2', 'Demo', now, ''),
      ]),
      throwsArgumentError,
    );
    expect(v.contains('item-1'), isFalse);
    expect(book.batches, isEmpty);
    expect(v.people(), isEmpty);
  });
  testWidgets('首次导入支持取消、筛选和明确确认，不写入未勾选的内容', (t) async {
    var cancel = true;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<int>(
                MaterialPageRoute(
                  builder: (_) => MemoryImport(
                    v,
                    pick: (_) async => cancel
                        ? null
                        : [bytes('模拟参观'), bytes('模拟保留在文件'), Uint8List(0)],
                  ),
                ),
              ),
              child: const Text('开始'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String title) async {
      final item = find.text(title);
      await t.ensureVisible(item);
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tap('开始');
    await tap('三星笔记 .txt');
    expect(v.people(), isEmpty);
    cancel = false;
    await tap('三星笔记 .txt');
    expect(find.textContaining('无可用文字 1'), findsOneWidget);
    await t.enterText(find.byType(TextField), '参观');
    await t.pumpAndSettle();
    await tap('选中筛选结果（1）');
    expect(v.people(), isEmpty);
    await tap('确认导入 1 条');
    expect(v.timeline(0).single['raw'], '模拟参观');
    await tap('开始');
    await tap('查看或撤销导入批次');
    await tap('撤销这批');
    await tap('确认撤销');
    expect(v.timeline(0), isEmpty);
  });
}
