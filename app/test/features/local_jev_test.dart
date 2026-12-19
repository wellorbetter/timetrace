import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/people_vault/people_vault.dart';
import 'package:timetrace_app/src/features/local_jev/local_jev.dart';

void main() {
  SourceText s(String text) =>
      SourceText('mock', 'Demo', DateTime.utc(2031), text);
  test('默认离线，空白和重复不触发，明确承诺无需服务', () async {
    final j = LocalJev();
    expect(await j.judge(s(' ')), isNull);
    expect((await j.judge(s('记得 带票')))!.action, Suggestion.remind);
    expect(await j.judge(s(' 记得  带票 ')), isNull);
    expect((await j.judge(s('改到周日')))!.action, Suggestion.update);
    expect((await j.judge(s('新草案')))!.action, Suggestion.record);
    expect(j.calls, 0);
  });
  test('明确改期保留变更提示，未指明新计划的取消仍然取消', () {
    final change = LocalJev.offline(s('这周不去了，改到下周'));
    expect(change.action, Suggestion.update);
    expect(change.owner, Responsibility.none);
    expect(LocalJev.offline(s('这周不去了')).owner, Responsibility.cancelled);
  });
  test('本机模拟模型限制输入和调用数，失败留待核对', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final j = LocalJev(
      port: server.port,
      budget: 3,
      readAsset: (path) => File(path).readAsString(),
    );
    final prompts = <String>[];
    server.listen((req) async {
      expect(req.uri.path, '/api/chat');
      final data = jsonDecode(await utf8.decoder.bind(req).join());
      expect(data['think'], false);
      prompts.add(data['messages'][1]['content']);
      final answers = [
        '{"action":"record","summary":"参观"}',
        '{"action":"ignore","summary":""}',
        '?',
      ];
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'message': {'content': answers[prompts.length - 1]},
        }),
      );
      await req.response.close();
    });
    final c = await j.judge(s('星' * 1600), model: true);
    expect(c!.summary, '参观');
    expect(c.source.text.length, 1600);
    expect(prompts.single.length, 1200);
    expect(await j.judge(s('无关'), model: true), isNull);
    expect((await j.judge(s('异常'), model: true))!.fromModel, isFalse);
    expect((await j.judge(s('超额'), model: true))!.action, Suggestion.record);
    expect(prompts, hasLength(3));
  });
}
