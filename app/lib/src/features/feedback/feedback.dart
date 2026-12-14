import 'package:flutter/material.dart';
import '../memory/project_book.dart';
import '../memory/follow_up.dart';
import 'rating.dart';

void rateReminder(
  ProjectBook book,
  FollowUp step,
  Rating rating,
  DateTime now,
) {
  step.rating = rating;
  switch (rating) {
    case Rating.helpful:
      break;
    case Rating.irrelevant:
      step.later = now.add(const Duration(hours: 1));
    case Rating.stop:
      step.status = FollowStatus.cancelled;
      step.unlink();
  }
  book.save();
}

class ReminderFeedback extends StatelessWidget {
  const ReminderFeedback(this.book, this.step, {super.key});
  final ProjectBook book;
  final FollowUp step;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: PopupMenuButton<Rating>(
      onSelected: (value) => rateReminder(book, step, value, DateTime.now()),
      itemBuilder: (context) => [
        for (final rating in Rating.values)
          PopupMenuItem(value: rating, child: Text(rating.label)),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          '提醒反馈 · ${step.rating?.label ?? "选择"} ▾',
          style: Theme.of(context).textTheme.labelLarge,
        ),
      ),
    ),
  );
}
