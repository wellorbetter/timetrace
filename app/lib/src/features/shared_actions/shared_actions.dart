import '../memory/follow_up.dart';

bool applyConfirmedAction(FollowUp step, String? action, DateTime now) {
  if (action == 'complete' &&
      step.canFinish &&
      step.status == FollowStatus.done) {
    return true;
  }
  if (!step.due(now)) return false;
  switch (action) {
    case 'complete' when step.canFinish:
      step.status = FollowStatus.done;
    case 'snooze' when step.canSnooze:
      step.later = now.add(const Duration(hours: 1));
    default:
      return false;
  }
  return true;
}
