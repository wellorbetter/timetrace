import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/preferences/preferences.dart';
import 'package:timetrace_app/src/features/weekly_review/weekly_review.dart';

void main() {
  test(
    'only confirmed projects get priority and ignored candidates persist',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/book.json');
      final b = ProjectBook(file);
      final now = DateTime(2026, 5, 20, 15);
      for (final i in [1, 2]) {
        b.put(
          Moment.quick(
            now.subtract(Duration(days: i)),
            project: 'Album',
            note: 'test',
          ),
        );
      }
      b.put(Moment.quick(now, project: 'Other', note: 'latest'));
      b.organize();
      expect(ProjectWeek.recent(b, now).first.name, 'Other');
      b.reviewed['Album'] = true;
      expect(ProjectWeek.recent(b, now).first.name, 'Album');
      expect(preferenceAnswers(b, '常用项目').single, contains('Album'));
      b.reviewed['Album'] = false;
      b.preferences['阅读'] = '先看摘要';
      b.save();
      b.dispose();
      final reloaded = ProjectBook(file);
      addTearDown(reloaded.dispose);
      expect(reloaded.reviewed['Album'], false);
      expect(ProjectWeek.recent(reloaded, now).first.name, 'Other');
      expect(preferenceAnswers(reloaded, '我的偏好').single, '阅读 · 先看摘要');
    },
  );
  testWidgets('edit and forget a preference without changing memories', (
    t,
  ) async {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: PreferencesButton(b))));
    Future<void> tap(String s) async {
      await t.tap(find.text(s));
      await t.pumpAndSettle();
    }

    await tap('常用与偏好');
    await tap('写下偏好');
    await t.enterText(find.byType(TextFormField).first, '阅读');
    await t.enterText(find.byType(TextFormField).last, '摘要');
    await t.pump();
    await tap('保存');
    await tap('阅读');
    await t.enterText(find.byType(TextFormField).last, '原文');
    await t.pump();
    await tap('保存');
    expect(preferenceAnswers(b, '阅读偏好').single, '阅读 · 原文');
    await tap('忘记');
    expect(preferenceAnswers(b, '我的偏好'), isEmpty);
    expect(b.visible, isEmpty);
  });
}
