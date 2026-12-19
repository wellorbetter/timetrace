import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/recall.dart';
import 'package:timetrace_app/src/features/memory/resume_strip.dart';
import 'package:timetrace_app/src/features/memory/background_access.dart';

void main() {
  testWidgets(
    'open project search, edit, confirm follow-up, return and complete',
    (t) async {
      final book = ProjectBook(null);
      final d = DateTime.now().subtract(const Duration(days: 3));
      final first = Moment(
        d,
        d.add(const Duration(minutes: 5)),
        'Editor',
        'Album',
        'Import',
      );
      book.put(first);
      book.put(
        Moment(
          d.add(const Duration(hours: 1)),
          d.add(const Duration(hours: 2)),
          'Editor',
          'Other',
          'Not this',
        ),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [projectBookProvider.overrideWithValue(book)],
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [RecallButton(), ResumeStrip(), BackgroundSettings()],
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('找回项目与决定'));
      await t.enterText(find.byType(TextField).first, 'Album');
      await t.pumpAndSettle();
      expect(find.textContaining('Not this'), findsNothing);
      await tap(find.text('修正'));
      await t.enterText(find.byType(TextFormField).at(1), 'Offline import');
      await tap(find.text('保存在本机'));
      expect(book.moments[first.id]!.note, 'Offline import');
      expect(book.steps, isEmpty);
      await tap(find.text('建议跟进 · 确认后生效'));
      await t.enterText(find.byType(TextFormField).last, 'Try again');
      await tap(find.text('确认跟进'));
      expect(book.steps[first.id]!.action, 'Try again');
      await tap(find.text('关闭'));
      await tap(find.text('选择项目，接上上次'));
      await tap(find.text('Other'));
      expect(find.textContaining('Try again'), findsNothing);
      await tap(find.text('Other'));
      await tap(find.text('Album'));
      expect(find.textContaining('Try again'), findsOneWidget);
      await tap(find.text('已完成'));
      expect(find.textContaining('Try again'), findsNothing);
      expect(book.moments[first.id]!.note, 'Offline import');
      await tap(find.text('查看范围'));
      expect(find.textContaining('请先在项目记录中'), findsOneWidget);
      await tap(find.text('取消'));
      await t.pumpWidget(const SizedBox.shrink());
      book.dispose();
    },
  );
}
