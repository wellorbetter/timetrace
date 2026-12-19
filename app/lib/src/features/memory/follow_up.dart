import 'dart:math';

import '../feedback/rating.dart';

enum ProgressPhase {
  filtered('本机判定 · 未唤醒'),
  requested('判定相关 · 已请求'),
  suggestion('复查重复导入'),
  failed('请求未完成 · 未展示'),
  observed('已唤醒 · 同名不足以证明内容相同'),
  quiet('已唤醒 · 静默');

  const ProgressPhase(this.label);
  final String label;
}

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
  String? taskId;
  String? evidenceId;
  String? pairing;
  String? sharedSummary;
  bool canFinish = false;
  bool canSnooze = false;
  String get sharedRights => [if (canFinish) "可确认完成", if (canSnooze) "可延后", if (!canFinish && !canSnooze) "只读"].join("、");
  void share(String summary, {required bool writable, bool snooze = false}) {
    final random = Random.secure();
    pairing = List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    sharedSummary = summary;
    canFinish = writable;
    canSnooze = snooze;
  }

  void unlink() {
    pairing = null;
    sharedSummary = null;
    canFinish = false;
    canSnooze = false;
  }

  Rating? rating;
  ProgressPhase? phase;
  void clearEvidence() {
    evidenceId = null;
    phase = null;
  }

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
    if (row['rating'] != null) rating = Rating.values.byName(row['rating']);
    pairing = row['pairing'];
    sharedSummary = row['summary'];
    canFinish = row['canFinish'] ?? false;
    canSnooze = row['canSnooze'] ?? false;
    taskId = row['taskId'];
    evidenceId = row['evidenceId'];
    if (row['phase'] != null) phase = ProgressPhase.values.byName(row['phase']);
    status = FollowStatus.values.byName(row['state']);
    if (row['later'] != null) later = DateTime.parse(row['later']);
  }
  Map<String, dynamic> toJson() => {
    if (pairing != null) ...{
      'pairing': pairing,
      'summary': sharedSummary,
      'canFinish': canFinish,
      if (canSnooze) 'canSnooze': true,
    },
    if (rating != null) 'rating': rating!.name,
    'phase': phase?.name,
    'evidenceId': evidenceId,
    if (taskId != null) 'taskId': taskId,
    'id': id,
    'source': source,
    'action': action,
    'trigger': trigger.name,
    'until': until.toUtc().toIso8601String(),
    'later': later?.toUtc().toIso8601String(),
    'state': status.name,
  };
}
