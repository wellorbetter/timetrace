import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/device_transfer/device_transfer.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';

void main() {
  final at = DateTime.utc(2026, 5, 15, 10);
  final source = Moment.quick(
    at,
    project: 'Album',
    note: 'Sketch',
    decision: true,
  );
  test(
    'export omits activity, excluded notes, unrelated fields and invalid input',
    () {
      final payload = packNotes([
        source,
        Moment(
          at,
          at.add(const Duration(minutes: 2)),
          'Editor',
          'Album',
          'Activity',
        ),
        Moment(at, at, '', '', 'Hidden', excluded: true),
      ]);
      expect(
        payload,
        isNot(contains(RegExp('Activity|Editor|Hidden|pairing'))),
      );
      expect(parseNotes(payload).single.id, source.id);
      for (final bad in [
        '{}',
        'not json',
        payload.replaceFirst('{"at"', '{"link":1,"at"'),
        packNotes([source, source]),
      ]) {
        expect(() => parseNotes(bad), throwsFormatException);
      }
    },
  );
  test(
    'preview and repeated import are safe, explicit conflicts do not trigger actions',
    () {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      final notes = parseNotes(packNotes([source]));
      b.onProgress = (_) => fail('unexpected background request');
      expect(b.visible, isEmpty);
      expect(importNotes(b, notes, {}), 1);
      expect(importNotes(b, notes, {}), 0);
      final edited = [Moment.quick(at, note: 'edit')];
      expect(importNotes(b, edited, {}), 0);
      expect(b.visible.single.note, 'Sketch');
      expect(importNotes(b, edited, {source.id}), 1);
      expect(b.visible.single.note, 'edit');
      b.steps[source.id] = FollowUp(source.id, 'stay', Trigger.project, at);
      expect(importNotes(b, notes, {source.id}), 0);
      expect(b.steps, hasLength(1));
      b.put(Moment(at, at, '', '', 'hidden', excluded: true));
      expect(importNotes(b, notes, {source.id}), 0);
      expect(b.visible, isEmpty);
    },
  );
}
