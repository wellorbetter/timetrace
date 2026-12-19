import '../../../bridge/accounting.dart';
import '../../browsing/models/feed_fragment.dart';

/// Contiguous evidence within one visible day bucket, newest run first.
class ActivityRun {
  ActivityRun._(this.fragment, DateTime start, DateTime end)
    : intervals = [(start: start, end: end)];

  final FeedFragment fragment;
  final List<({DateTime start, DateTime end})> intervals;
  DateTime get start => intervals.first.start;
  DateTime get end => intervals.last.end;
  Duration get duration => end.difference(start);

  static List<ActivityRun> inBucket(
    List<FeedFragment> fragments,
    DateTime start,
    DateTime end,
  ) {
    final ordered = fragments.toList()
      ..sort((a, b) => a.visibleStartUtc.compareTo(b.visibleStartUtc));
    final runs = <ActivityRun>[];
    for (final row in ordered) {
      final from = row.visibleStartUtc.isAfter(start)
          ? row.visibleStartUtc
          : start;
      final to = row.visibleEndUtc.isBefore(end) ? row.visibleEndUtc : end;
      if (!from.isBefore(to)) continue;

      final last = runs.lastOrNull;
      if (last != null &&
          last.end == from &&
          row.state == AccountingStateDto.active &&
          last.fragment.state == row.state &&
          row.appDisplayName != null &&
          last.fragment.appDisplayName == row.appDisplayName &&
          last.fragment.windowId == row.windowId &&
          last.fragment.pageId == row.pageId) {
        last.intervals.add((start: from, end: to));
      } else {
        runs.add(ActivityRun._(row, from, to));
      }
    }
    return runs.reversed.toList(growable: false);
  }
}
