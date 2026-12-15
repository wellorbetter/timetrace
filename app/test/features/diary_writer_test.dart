import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/diary_writer/diary_writer.dart';
import 'package:timetrace_app/src/features/browsing/providers/ai_connection_provider.dart';
import 'package:timetrace_app/src/features/browsing/providers/diary_generation_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

class _Enabled extends AiEnabledNotifier {
  @override
  bool build() => true;
}

class _Model extends DeepSeekModelNotifier {
  @override
  String build() => 'fixture';
}

void main() {
  final rows = [
    Moment.quick(
      DateTime(2026, 4, 15, 16),
      project: 'Album',
      note: 'Keep originals',
      decision: true,
    ),
  ];
  test(
    'handset diary is appended locally, without adding it to the outline',
    () {
      const input =
          '{"version":1,"id":"demo-route","at":1893456000000,"text":"虚构公园"}';
      expect(appendHandsetNote('原稿', input), contains('虚构公园'));
      expect(appendHandsetNote('原稿', input), startsWith('原稿'));
      expect(abstractOutline(rows), isNot(contains('虚构公园')));
      expect(() => appendHandsetNote('原稿', '{}'), throwsFormatException);
    },
  );

  test('private prose never enters the model outline', () {
    expect(localStory(rows), contains('Keep originals'));
    expect(
      abstractOutline(rows),
      isNot(contains(RegExp('Album|Keep originals|2026|16:00'))),
    );
  });
  for (final fail in [true, false]) {
    testWidgets(
      'preview and explicit confirmation then editable draft fail=$fail',
      (t) async {
        String? sent;
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              aiEnabledProvider.overrideWith(_Enabled.new),
              deepSeekKeyProvider.overrideWithValue('mock'),
              deepSeekModelProvider.overrideWith(_Model.new),
              diaryRequesterProvider.overrideWithValue(({
                required key,
                required model,
                required summary,
              }) async {
                sent = summary;
                if (fail) throw Exception();
                return '生成开头';
              }),
            ],
            child: MaterialApp(home: Scaffold(body: DiaryWriter(rows))),
          ),
        );
        Future<void> tap(String text) async {
          await t.tap(find.text(text).last);
          await t.pumpAndSettle();
        }

        await t.enterText(find.byType(TextField), 'My edit');
        await tap('预览 AI 提纲');
        await tap('取消');
        expect(sent, isNull);
        await tap('预览 AI 提纲');
        await tap('发送提纲');
        expect(sent, abstractOutline(rows));
        expect(
          t.widget<TextField>(find.byType(TextField)).controller!.text,
          fail ? 'My edit' : '生成开头\n\nMy edit',
        );
      },
    );
  }
}
