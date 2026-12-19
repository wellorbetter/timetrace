import '../browsing/models/browsing_state.dart';

DateTime? selectedReviewDay(DateRangeSelection range, DateTime now) {
  switch (range.range) {
    case DateRange.yesterday:
      return DateTime(now.year, now.month, now.day - 1);
    case DateRange.custom:
      return range.day ?? range.startUtc?.toLocal();
    default:
      return null;
  }
}

DateTime noteInstant(DateTime? day, DateTime now) => day == null
    ? now.toUtc()
    : DateTime(
        day.year,
        day.month,
        day.day,
        now.hour,
        now.minute,
        now.second,
        now.millisecond,
        now.microsecond,
      ).toUtc();
