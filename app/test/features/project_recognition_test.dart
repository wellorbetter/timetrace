import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/bridge/accounting.dart';
import 'package:timetrace_app/src/features/browsing/models/feed_fragment.dart';
import 'package:timetrace_app/src/features/project_recognition/project_recognition.dart';

void main() {
  final start = DateTime.utc(2026, 5, 1), end = DateTime.utc(2026, 5, 1, 1);
  FeedFragment row(
    String title, [
    AccountingStateDto state = AccountingStateDto.active,
  ]) => FeedFragment(
    originalStartUtc: start,
    originalEndUtc: end,
    visibleStartUtc: start,
    visibleEndUtc: end,
    appId: 'Editor',
    windowId: title,
    state: state,
  );
  test('unique aliases only and suggestions never retain the title', () {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    final rows = [
      row('Album draft'),
      row('Print copy'),
      row('Album Print'),
      row('Print', AccountingStateDto.privacyExcluded),
    ];
    expect(suggestions(b, rows), isEmpty);
    b.aliases.addAll([
      (app: 'Editor', alias: 'album', project: 'A'),
      (app: 'Editor', alias: 'Print', project: 'B'),
    ]);
    final hits = suggestions(b, rows);
    expect(hits.map((m) => m.project), ['A', 'B']);
    expect(b.moments, isEmpty);
    b.put(hits.first);
    expect(b.visible.single.toJson().values.join(), isNot(contains('draft')));
    expect(suggestions(b, rows), isEmpty);
    b.forget(b.visible.single.id);
    b.aliases.clear();
    expect(suggestions(b, rows), isEmpty);
  });
  test('manual exclusions suppress partial overlaps', () {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    b.aliases.add((app: 'Editor', alias: 'Print', project: 'B'));
    b.put(
      Moment(
        start,
        start.add(const Duration(minutes: 1)),
        'Editor',
        '',
        '',
        excluded: true,
      ),
    );
    expect(suggestions(b, [row('Print')]), isEmpty);
  });
}
