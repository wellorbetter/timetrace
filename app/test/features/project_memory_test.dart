import 'dart:io';
import 'package:timetrace_app/src/features/project_memory/project_memory.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  final now = DateTime(2026, 5, 7);
  test(
    'decisions track visible days, persisted goal is independently forgotten',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/test.json');
      final b = ProjectBook(file);
      for (final i in [1, 2]) {
        b.put(
          Moment.quick(
            DateTime(2026, 5, i),
            project: 'Album',
            note: 'v$i',
            decision: true,
          ),
        );
      }
      b.goals['Album'] = 'Print';
      b.save();
      b.dispose();
      final loaded = ProjectBook(file);
      addTearDown(loaded.dispose);
      expect(loaded.goals['Album'], 'Print');
      final g = ProjectTimeline.collect(loaded, now).single;
      expect(g.days, 2);
      expect(g.decisions.first.note, 'v2');
      loaded.forget(g.entries.first.id);
      expect(ProjectTimeline.collect(loaded, now).single.days, 1);
      loaded.goals.remove('Album');
      loaded.save();
      expect(loaded.visible, hasLength(1));
    },
  );
  test('explicit unfinished cue only, ignores confirmed or declined items', () {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    final m = Moment.quick(
      DateTime(2026, 5, 6),
      project: 'Album',
      note: '明天继续排版',
    );
    b.put(m);
    b.put(
      Moment.quick(DateTime(2026, 5, 6, 10), project: 'Album', note: '待办已完成'),
    );
    expect(unfinished(b, now).single, m);
    expect(b.steps, isEmpty);
    b.ignored.add(m.id);
    expect(unfinished(b, now), isEmpty);
    b.ignored.clear();
    b.steps[m.id] = FollowUp(m.id, '排版', Trigger.project, now);
    expect(unfinished(b, now), isEmpty);
  });
}
