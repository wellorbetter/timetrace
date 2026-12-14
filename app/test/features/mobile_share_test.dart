import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/screen_sources/screen_sources.dart';
import 'package:timetrace_app/src/features/local_jev/local_jev.dart';

void main() {
  test('手机导出协议在桌面保留原文、来源与改期建议', () async {
    final source = readShare(
      await File('../mobile/src/test/resources/fixture.json').readAsString(),
    );
    expect(source.at, DateTime.utc(2030));
    expect(source.key, 'share:demo-03');
    expect(source.app, 'Android');
    expect(source.text, '模拟参观改到周日，记得带票');
    expect((await LocalJev().judge(source))!.action, Suggestion.update);
  });
}
