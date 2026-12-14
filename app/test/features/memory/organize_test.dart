import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  testWidgets(
    'quiet consolidation keeps history, rejection and explicit latest decision',
    (tester) async {
      final book = ProjectBook(null);
      addTearDown(book.dispose);
      Moment mark(int day, String note, {bool decision = true}) => Moment(
        DateTime.utc(2026, 5, day, 11),
        DateTime.utc(2026, 5, day, 12),
        'Editor',
        'Album',
        note,
        decision: decision,
      );
      final first = mark(1, 'Map'), next = mark(2, 'Import');
      book.put(first);
      book.put(next);
      book.put(mark(3, 'Look', decision: false));
      await tester.pump(const Duration(seconds: 31));
      expect(book.latest['Album'], next.id);
      expect(book.search('Album'), hasLength(3));
      expect(book.repeated, contains('Album'));
      book.reviewed['Album'] = false;
      var changes = 0;
      book.addListener(() => changes++);
      book.organize();
      expect(changes, 0);
      book.forget(next.id);
      book.organize();
      expect(book.latest['Album'], first.id);
      expect(book.reviewed['Album'], isFalse);
      expect(book.search('Import'), isEmpty);
    },
  );
}
