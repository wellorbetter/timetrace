import 'package:flutter/material.dart';
import '../task_actions/task_actions.dart';
import 'follow_up.dart';
import 'local_share.dart';
import 'project_book.dart';

class FollowControls extends StatelessWidget {
  const FollowControls(this.book, this.m, {this.manage = false, super.key});
  final bool manage;
  final ProjectBook book;
  final Moment m;
  Future<void> _edit(BuildContext context, FollowUp? step) async {
    var action = step?.action ?? m.note;
    var condition = step?.trigger ?? Trigger.project;
    final now = DateTime.now();
    var until = step?.until.toLocal() ?? now.add(const Duration(days: 30));
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: const Text('确认下一步'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('来源 · ${m.stamp} · ${m.project}\n${m.note}'),
                  TextFormField(
                    initialValue: action,
                    maxLength: 240,
                    decoration: const InputDecoration(labelText: '下一步'),
                    onChanged: (v) => set(() => action = v.trim()),
                  ),
                  DropdownButton<Trigger>(
                    isExpanded: true,
                    value: condition,
                    onChanged: (v) => set(() => condition = v!),
                    items: const [
                      DropdownMenuItem(
                        value: Trigger.project,
                        child: Text('回到这个项目时'),
                      ),
                      DropdownMenuItem(
                        value: Trigger.photoImport,
                        child: Text('照片去重测试有新进展时'),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        firstDate: now,
                        lastDate: DateTime(now.year + 10),
                      );
                      if (date != null && context.mounted) {
                        set(
                          () => until = DateTime(
                            date.year,
                            date.month,
                            date.day + 1,
                          ),
                        );
                      }
                    },
                    child: Text('截止到 ${until.toString().substring(0, 16)}'),
                  ),
                  const Text('到期、完成、取消或移除来源后停止。'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('返回'),
            ),
            FilledButton(
              onPressed: action.isEmpty || action.length > 240
                  ? null
                  : () {
                      if (step == null) {
                        book.steps[m.id] = FollowUp(
                          m.id,
                          action,
                          condition,
                          until,
                        );
                      } else {
                        step
                          ..action = action
                          ..trigger = condition
                          ..until = until
                          ..later = null
                          ..clearEvidence()
                          ..unlink();
                      }
                      book.save();
                      Navigator.pop(context);
                    },
              child: const Text('确认跟进'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final step = book.steps[m.id];
    final now = DateTime.now();
    if (step == null ||
        step.status != FollowStatus.active ||
        !step.until.isAfter(now)) {
      return Wrap(
        children: [
          if (step != null && step.pairing != null)
            TextButton(
              onPressed: () {
                step.unlink();
                book.save();
              },
              child: const Text('撤销本机共享'),
            ),
          TextButton.icon(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add_task_rounded),
            label: Text(
              step == null
                  ? '建议跟进 · 确认后生效'
                  : '${step.status == FollowStatus.done ? "已完成" : "已停止"} · 重新跟进',
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!manage)
          ShareAction(book, step)
        else if (step.pairing != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(step.canFinish ? '本机共享 · 可确认完成' : '本机共享 · 只读'),
              TextButton(
                onPressed: () {
                  step.unlink();
                  book.save();
                },
                child: const Text('撤销本机共享'),
              ),
            ],
          ),
        if (step.phase != null) Text(step.phase!.label),
        Text('下一步 · ${step.action}'),
        Text(
          '${step.condition} · 截止 ${step.until.toLocal().toString().substring(0, 16)}',
        ),
        if (step.later?.isAfter(now) ?? false)
          Text('稍后至 ${step.later!.toLocal().toString().substring(0, 16)}'),
        Wrap(
          children: [
            if (step.taskId == null)
              TaskAction(step.action, onSaved: (id) {
                step.taskId = id;
                book.save();
              })
            else
              TextButton(onPressed: () {step.taskId = null; book.save();}, child: const Text('解除任务关联')),
            TextButton(
              onPressed: () => _edit(context, step),
              child: const Text('修改条件'),
            ),
            TextButton(
              onPressed: () {
                final current = DateTime.now();
                step.later = step.later?.isAfter(current) == true
                    ? null
                    : current.add(const Duration(hours: 1));
                book.save();
              },
              child: Text(step.later?.isAfter(now) == true ? '恢复跟进' : '一小时后'),
            ),
            for (final status in [FollowStatus.done, FollowStatus.cancelled])
              TextButton(
                onPressed: () {
                  step.status = status;
                  book.save();
                },
                child: Text(status == FollowStatus.done ? '已完成' : '不再跟进'),
              ),
          ],
        ),
      ],
    );
  }
}
