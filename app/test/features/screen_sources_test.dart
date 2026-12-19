import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/screen_sources/screen_sources.dart';

void main() {
  final start = DateTime.utc(2030);
  test('只接受选择的一条交接记录', () {
    final data = {
      'version': 1,
      'id': 'fixture-1',
      'at': start.millisecondsSinceEpoch,
      'text': '模拟参观',
    };
    final item = readShare(jsonEncode(data));
    expect(item.at, start);
    expect(item.key, 'share:fixture-1');
    expect(item.text, '模拟参观');
    for (final v in [
      {...data, 'text': ' '},
      {...data, 'at': -1},
      {...data, 'version': 2},
      [data],
    ]) {
      expect(() => readShare(jsonEncode(v)), throwsFormatException);
    }
  });
  test('会话按应用、类型和时间过滤，分页去重和取消在途结果', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final s = ScreenSession('Demo', start, port: server.port, pageSize: 3);
    final latch = Completer<void>();
    var cancel = false;
    Map frame(int id, {String app = 'Demo', String type = 'OCR'}) => {
      'type': type,
      'content': {
        'frame_id': id,
        'timestamp': start.add(Duration(seconds: id)).toIso8601String(),
        'text': '模拟$id',
        'app_name': app,
      },
    };
    final data = [
      frame(1),
      frame(-1),
      frame(5, app: 'Blocked'),
      frame(4, type: 'Audio'),
      frame(90),
      frame(2),
      frame(1),
    ];
    server.listen((req) async {
      final q = req.uri.queryParameters;
      expect(q['app_name'], 'Demo');
      expect(q['content_type'], 'ocr');
      if (cancel) {
        latch.complete();
        return;
      }
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'data': data.skip(int.parse(q['offset']!)).take(3).toList(),
        }),
      );
      await req.response.close();
    });
    final end = start.add(const Duration(minutes: 1));
    expect((await s.poll(end)).map((s) => s.text), ['模拟1', '模拟2']);
    expect(await s.poll(end), isEmpty);
    cancel = true;
    final reading = s.poll(end);
    await latch.future;
    s.stop();
    expect(await reading, isEmpty);
    expect(await s.poll(end), isEmpty);
  });
}
