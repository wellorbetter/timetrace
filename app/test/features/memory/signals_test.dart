import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/background_access.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/resume_strip.dart';

void main() {
  test('filter, silent progress, one grounded review and removal', () async {
    final b = ProjectBook(null);
    final a = BackgroundAccess();
    addTearDown(a.dispose);
    final now = DateTime.now();
    Moment row(int h, String text, {String p = 'Album'}) => Moment(
      now.subtract(Duration(hours: 10 - h)),
      now.subtract(Duration(hours: 9 - h)),
      'Editor',
      p,
      text,
    );
    final first = row(0, '去重');
    b.put(first);
    final s = FollowUp(
      first.id,
      'Check',
      Trigger.photoImport,
      now.add(const Duration(days: 1)),
    );
    b.steps[first.id] = s;
    var sent = 0;
    await a.allow(s.id, (path, fields) async {
      if (path.endsWith('grant')) return {'grant': 'example'};
      sent++;
      return {
        'evidence': fields['evidence'],
        'action': fields['evidence'] == 'duplicate' ? 'review' : 'observe',
      };
    });
    Future<void> submit(Moment m) async {
      b.put(m);
      await a.assess(b, m);
    }

    await submit(row(1, '同名照片已导入', p: 'Other'));
    await submit(row(2, '换图标'));
    expect(sent, 0);
    await submit(row(3, '两张同名照片都成功导入'));
    expect(sent, 1);
    expect(resumeProject(b, 'Album', now), isEmpty);
    final m = row(4, '同一张照片导入两次，列表仍有两份');
    await submit(m);
    await submit(m);
    expect(sent, 2);
    expect(resumeProject(b, 'Album', now), [first]);
    b.forget(m.id);
    expect(resumeProject(b, 'Album', now), isEmpty);
    s.status = FollowStatus.done;
    await submit(row(5, m.note));
    expect(sent, 2);
  });
}
