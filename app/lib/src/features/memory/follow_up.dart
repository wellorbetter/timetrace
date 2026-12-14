import 'dart:math';

enum Trigger { project, photoImport }

enum FollowStatus { active, done, cancelled }

class FollowUp {
  FollowUp(this.source, this.action, this.trigger, this.until)
    : id = List.generate(
        16,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
  final String id, source;
  String action;
  Trigger trigger;
  DateTime until;
  DateTime? later;
  FollowStatus status = FollowStatus.active;

  bool due(DateTime now) =>
      status == FollowStatus.active &&
      until.isAfter(now) &&
      !(later?.isAfter(now) ?? false);
  String get condition => trigger == Trigger.project ? '回到项目' : '出现照片去重测试进展';

  FollowUp.fromJson(Map<String, dynamic> row)
    : id = row['id'],
      source = row['source'],
      action = row['action'],
      trigger = Trigger.values.byName(row['trigger']),
      until = DateTime.parse(row['until']) {
    status = FollowStatus.values.byName(row['state']);
    if (row['later'] != null) later = DateTime.parse(row['later']);
  }
  Map<String, dynamic> toJson() => {
    'id': id,
    'source': source,
    'action': action,
    'trigger': trigger.name,
    'until': until.toUtc().toIso8601String(),
    'later': later?.toUtc().toIso8601String(),
    'state': status.name,
  };
}
