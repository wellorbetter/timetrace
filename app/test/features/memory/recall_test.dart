import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test(
    'recall follows current sources, never derives facts from an old draft',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/moments.json');
      final d = DateTime.utc(2026, 3, 2, 12);
      final a = Moment(
        d,
        d.add(const Duration(minutes: 5)),
        'Editor',
        'Album',
        '先做离线导入',
      );
      final b = ProjectBook(file)
        ..put(a)
        ..link('draft', [a.id]);
      expect(ProjectBook(file).search('album').single.note, a.note);
      expect(b.search('离线').single.start, d);
      b.put(Moment(a.start, a.end, a.app, 'Tools', a.note));
      expect(b.search('Album'), isEmpty);
      b.forget(a.id);
      expect(ProjectBook(file).search('离线'), isEmpty);
      expect(ProjectBook(file).links['draft'], [a.id]);
    },
  );
}
