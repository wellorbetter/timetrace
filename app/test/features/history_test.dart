import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/history/memory_history.dart';
import 'package:timetrace_app/src/features/browsing/models/browsing_state.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  testWidgets(
    'switch layers without rewriting the source or requesting activity',
    (t) async {
      final b = ProjectBook(null);
      final day = DateTime(2026, 5, 2);
      final note = Moment.quick(
        day,
        project: 'Album',
        note: 'First',
        decision: true,
      );
      b.put(note);
      b.put(Moment.quick(DateTime(2026, 5, 1, 10), note: 'Old'));
      b.put(
        Moment(
          day.add(const Duration(hours: 1)),
          day.add(const Duration(hours: 2)),
          'Editor',
          'Hidden',
          'Secret',
          excluded: true,
        ),
      );
      await t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  const HistorySwitch(),
                  Consumer(
                    builder: (c, ref, _) =>
                        ref.watch(historyLayerProvider) == HistoryLayer.memory
                        ? MemoryDays(
                            b,
                            const DateRangeSelection(DateRange.today),
                            day,
                          )
                        : const Text('Application records'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Application records'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey(HistoryLayer.memory)));
      await t.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Old'), findsNothing);
      expect(find.text('Secret'), findsNothing);
      b.forget(note.id);
      await t.pumpAndSettle();
      expect(find.textContaining('还没有记忆'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey(HistoryLayer.apps)));
      await t.pumpAndSettle();
      expect(find.text('Application records'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      b.dispose();
    },
  );
}
