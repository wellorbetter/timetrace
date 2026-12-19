import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/event_diary.dart';

void main() {
  test('a clipped window may not reintroduce an excluded interval', () {
    final b = ProjectBook(null);
    final d = DateTime.utc(2026, 1, 1);
    DateTime at(int n) => d.add(Duration(minutes: n));
    b.put(Moment(d, at(5), 'Editor', 'X', 'hidden'));
    b.put(Moment(at(2), at(3), 'Editor', 'X', '', excluded: true));
    b.put(Moment(at(5), at(10), 'Editor', 'X', 'visible'));
    final draft = EventDiary(b, d, at(6));
    expect(draft.compose('usage'), isNot(contains('hidden')));
    expect(draft.forAi('usage'), endsWith('60'));
  });
  test(
    'regeneration groups notes and removes excluded facts from both paths',
    () {
      final b = ProjectBook(null);
      final d = DateTime.utc(2026, 1, 1);
      Moment row(int h, String note, {bool hidden = false}) => Moment(
        d.add(Duration(hours: h)),
        d.add(Duration(hours: h + 1)),
        'Editor',
        'Album',
        note,
        excluded: hidden,
      );
      b.put(row(0, 'Offline first'));
      b.put(row(1, 'Review'));
      EventDiary events() => EventDiary(b, d, d.add(const Duration(days: 1)));
      expect(events().compose('usage'), contains('Offline first'));
      expect(events().compose('usage'), events().compose('usage'));
      expect(events().forAi('usage'), 'usage');
      b.put(row(1, 'Review', hidden: true));
      expect(events().compose('usage'), isNot(contains('Review')));
      expect(events().forAi('usage'), isNot(contains('usage')));
      expect(events().forAi('usage'), isNot(contains('Offline')));
    },
  );
}
