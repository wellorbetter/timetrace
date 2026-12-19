import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/daily_review/daily_review.dart';
import 'package:timetrace_app/src/features/review_flow/review_flow.dart';
import 'package:timetrace_app/src/features/browsing/models/browsing_state.dart';
import 'package:timetrace_app/src/core/preferences/ui_preferences_controller.dart';
import '../ui_preferences_store_test.dart' show MemoryPreferencesBackend;

void main() {
  final now = DateTime(2026, 3, 1, 21);
  test(
    'historical note follows the selected day and range never fabricates one',
    () {
      final day = selectedReviewDay(
        const DateRangeSelection(DateRange.yesterday),
        now,
      );
      expect(noteInstant(day, now).toLocal(), DateTime(2026, 2, 28, 21));
      expect(
        selectedReviewDay(const DateRangeSelection(DateRange.month), now),
        isNull,
      );
    },
  );
  test('snooze survives restart without suppressing the following day', () {
    final prefs = MemoryPreferencesBackend();
    ProviderContainer open() => ProviderContainer(
      overrides: [uiPreferencesBackendProvider.overrideWithValue(prefs)],
    );
    final a = open();
    a.read(reviewTimeProvider.notifier)
      ..save(const ReviewTime(minutes: 1260))
      ..snooze(now);
    a.dispose();
    final b = open();
    addTearDown(b.dispose);
    final clock = b.read(reviewTimeProvider);
    expect(clock.due(now), isFalse);
    expect(clock.nextChange(now), now.add(const Duration(minutes: 15)));
    expect(clock.due(now.add(const Duration(minutes: 15))), isTrue);
    expect(clock.due(DateTime(2026, 3, 2, 21)), isTrue);
  });
}
