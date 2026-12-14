import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/event_diary.dart';
import 'package:timetrace_app/src/features/quick_note/quick_note.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  testWidgets(
    'quick capture works without a feed, rejects blanks and honors cancel',
    (t) async {
      final book = ProjectBook(null);
      await t.pumpWidget(
        ProviderScope(
          overrides: [projectBookProvider.overrideWithValue(book)],
          child: const MaterialApp(home: Scaffold(body: QuickNoteButton())),
        ),
      );
      Future<void> tap(Finder target) async {
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('随手记一句'));
      await t.enterText(find.byType(TextFormField).last, '   ');
      await t.pump();
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, '保存在本机'))
            .onPressed,
        isNull,
      );
      await tap(find.text('取消'));
      expect(book.visible, isEmpty);
      await tap(find.byTooltip('随手记一句'));
      await t.enterText(find.byType(TextFormField).first, 'Album');
      await t.enterText(find.byType(TextFormField).last, 'Offline first');
      await t.pump();
      await tap(find.byType(Checkbox));
      await tap(find.text('保存在本机'));
      expect(book.search('offline').single.decision, isTrue);
      expect(book.steps, isEmpty);
      expect(book.aliases, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      book.dispose();
    },
  );
  test(
    'point notes respect midnight without fabricating usage or AI facts',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notes.json');
      final midnight = DateTime(2026, 4, 2);
      final note = Moment.quick(midnight, project: 'Album', note: 'Offline');
      final initial = ProjectBook(file)..put(note);
      initial.dispose();
      final book = ProjectBook(file);
      final saved = book.search('Album').single;
      expect(saved.end.difference(saved.start), Duration.zero);
      expect(saved.app, isEmpty);
      expect(book.between(DateTime(2026, 4, 1), midnight), isEmpty);
      final draft = EventDiary(book, midnight, DateTime(2026, 4, 3));
      expect(draft.compose(''), contains('Offline'));
      expect(draft.forAi('facts'), 'facts');
      book.put(Moment.quick(midnight, project: 'Updated', note: 'Next'));
      expect(book.search('Album'), isEmpty);
      book.forget(saved.id);
      expect(book.search('Updated'), isEmpty);
      book.dispose();
    },
  );
}
