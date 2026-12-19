import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/background_access.dart';
import 'package:timetrace_app/src/features/follow_center/follow_center.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  testWidgets(
    'review, snooze, resume, revoke separately and complete without losing source',
    (t) async {
      final b = ProjectBook(null);
      final a = BackgroundAccess();
      final now = DateTime.now();
      final m = Moment.quick(now, project: 'Album', note: 'Import');
      b.put(m);
      final step = FollowUp(
        m.id,
        'Test',
        Trigger.photoImport,
        now.add(const Duration(days: 1)),
      );
      b.steps[m.id] = step;
      step.share('Example only', writable: false);
      await a.allow(step.id, (path, fields) async => {'grant': 'fixture'});
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            projectBookProvider.overrideWithValue(b),
            backgroundProvider.overrideWithValue(a),
          ],
          child: const MaterialApp(home: FollowCenter()),
        ),
      );
      Future<void> tap(String label) async {
        final target = find.text(label);
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      expect(find.textContaining(step.pairing!), findsNothing);
      expect(find.text('跟进中 · 1'), findsOneWidget);
      await tap('撤销后台授权');
      expect(a.stepId, isNull);
      expect(step.pairing, isNotNull);
      await tap('撤销本机共享');
      expect(step.pairing, isNull);
      await tap('一小时后');
      expect(find.text('稍后 · 1'), findsOneWidget);
      expect(b.eligible(step, now), isFalse);
      await tap('恢复跟进');
      expect(b.eligible(step, now), isTrue);
      await tap('已完成');
      expect(find.text('已结束 · 1'), findsOneWidget);
      expect(b.eligible(step, now), isFalse);
      expect(b.search('Import').single, m);
      await t.pumpWidget(const SizedBox.shrink());
      a.dispose();
      b.dispose();
    },
  );

  test('snooze can never extend a terminal or expired task', () {
    final now = DateTime.utc(2026, 1, 2);
    final s = FollowUp('point', 'Test', Trigger.project, now)
      ..later = now.add(const Duration(days: 1));
    expect(FollowGroup.of(s, now), FollowGroup.closed);
    s.until = now.add(const Duration(days: 2));
    s.status = FollowStatus.cancelled;
    expect(FollowGroup.of(s, now), FollowGroup.closed);
  });
}
