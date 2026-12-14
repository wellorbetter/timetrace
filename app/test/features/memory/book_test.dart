import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test(
    'manual assignments persist independently and exclude private review spans',
    () {
      final folder = Directory.systemTemp.createTempSync();
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File('${folder.path}/example.json');
      final book = ProjectBook(file);
      final d = DateTime.utc(2026, 5, 1);
      Moment mark(int h, String project, {bool skip = false}) => Moment(
        d.add(Duration(hours: h)),
        d.add(Duration(hours: h + 1)),
        'Editor',
        project,
        'First',
        excluded: skip,
      );
      book.put(mark(1, 'A'));
      book.put(mark(2, 'B'));
      expect(ProjectBook(file).visible.map((m) => m.project), ['A', 'B']);
      book.put(mark(1, 'C'));
      book.put(mark(2, 'B', skip: true));
      expect(
        ProjectBook(
          file,
        ).between(d, d.add(const Duration(days: 1))).single.project,
        'C',
      );
    },
  );
  test('aliases require opt-in and one unique project for that app', () {
    final b = ProjectBook(null);
    expect(b.match('Editor', 'photo'), isNull);
    b.aliases.add((app: 'Editor', alias: 'photo', project: 'A'));
    expect(b.match('Editor', 'Photo import'), 'A');
    expect(b.match('Other', 'photo'), isNull);
    b.aliases.add((app: 'Editor', alias: 'import', project: 'B'));
    expect(b.match('Editor', 'Photo import'), isNull);
  });
}
