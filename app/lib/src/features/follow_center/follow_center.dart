import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../memory/background_access.dart';
import '../memory/follow_controls.dart';
import '../memory/follow_up.dart';
import '../memory/project_book.dart';

enum FollowGroup {
  open('跟进中'),
  waiting('稍后'),
  closed('已结束');

  const FollowGroup(this.label);
  final String label;
  static FollowGroup of(FollowUp step, DateTime now) {
    if (step.status != FollowStatus.active || !step.until.isAfter(now)) {
      return closed;
    }
    return step.due(now) ? open : waiting;
  }
}

class FollowCenter extends ConsumerStatefulWidget {
  const FollowCenter({super.key});
  @override
  ConsumerState<FollowCenter> createState() => _CenterState();
}

class _CenterState extends ConsumerState<FollowCenter> {
  Timer? deadline;
  @override
  void dispose() {
    deadline?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(projectBookProvider);
    final access = ref.watch(backgroundProvider);
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('跟进与授权'),
      content: SizedBox(
        width: 580,
        height: 510,
        child: ListenableBuilder(
          listenable: Listenable.merge([book, access]),
          builder: (context, _) {
            final now = DateTime.now();
            final byState = <FollowGroup, List<FollowUp>>{};
            final times = <DateTime>[];
            for (final step in book.steps.values) {
              if (book.moments[step.source]?.excluded != false) continue;
              final group = FollowGroup.of(step, now);
              (byState[group] ??= []).add(step);
              if (group != FollowGroup.closed) times.add(step.until);
              if (group == FollowGroup.waiting) times.add(step.later!);
            }
            deadline?.cancel();
            if (times.isNotEmpty) {
              times.sort();
              deadline = Timer(times.first.difference(now), () {
                if (mounted) setState(() {});
              });
            }
            final granted = book.steps.values
                .where((s) => s.id == access.stepId)
                .firstOrNull;
            return ListView(
              children: [
                if (access.stepId == null)
                  const Text('后台增强已关闭。可在 AI 设置中单独授权。')
                else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('后台增强 · 单项授权'),
                    subtitle: Text(granted?.action ?? '原事项已移除'),
                    trailing: TextButton(
                      onPressed: access.revoke,
                      child: const Text('撤销后台授权'),
                    ),
                  ),
                if (byState.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('还没有跟进。先给记录填写项目，再在「项目与决定」中确认下一步。'),
                  ),
                for (final group in FollowGroup.values)
                  if (byState[group] case final List<FollowUp> steps) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 6),
                      child: Text(
                        '${group.label} · ${steps.length}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    for (final s in steps)
                      if (book.moments[s.source] case final Moment m)
                        Card(
                          key: ValueKey(s.id),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  m.project,
                                  style: theme.textTheme.titleSmall,
                                ),
                                Text(
                                  '来源 · ${m.stamp} · ${m.note.isEmpty ? m.app : m.note}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (group == FollowGroup.closed)
                                  Text(
                                    '${s.action} · ${s.status == FollowStatus.done
                                        ? "已完成"
                                        : s.status == FollowStatus.cancelled
                                        ? "已取消"
                                        : "已过期"}',
                                  ),
                                FollowControls(book, m, manage: true),
                              ],
                            ),
                          ),
                        ),
                  ],
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('返回项目'),
        ),
      ],
    );
  }
}
