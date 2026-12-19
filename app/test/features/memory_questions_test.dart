import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory_questions/memory_questions.dart';

void main() {
  final now = DateTime(2026, 5, 11, 10);
  test(
    'last week excludes Monday, unknown projects and unstated explanations',
    () {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      final item = Moment.quick(
        DateTime(2026, 5, 10),
        project: '相册',
        note: '保留原图',
        decision: true,
      );
      b.put(item);
      b.put(Moment.quick(now, project: '相册', note: '今天', decision: true));
      expect(askBook(b, '上周相册项目做了什么决定？', now).single.source, item);
      expect(askBook(b, '上周相册为什么决定？', now), isEmpty);
      expect(askBook(b, '上周日历的决定', now), isEmpty);
      b.put(
        Moment.quick(item.start, project: '相册', note: '为了清晰', decision: true),
      );
      expect(askBook(b, '上周相册为什么决定？', now).single.text, '为了清晰');
      b.forget(item.id);
      expect(askBook(b, '上周决定', now), isEmpty);
    },
  );
  test('only eligible follow ups are cited', () {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    final m = Moment.quick(now, project: '海报', note: '内容');
    b.put(m);
    b.steps[m.id] = FollowUp(
      m.id,
      '排版',
      Trigger.project,
      now.add(const Duration(days: 1)),
    );
    expect(askBook(b, '最近海报的下一步', now).single.text, '排版');
    b.put(Moment(now, now, '', '海报', '内容', excluded: true));
    expect(askBook(b, '最近海报的下一步', now), isEmpty);
  });
}
