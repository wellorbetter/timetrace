import 'package:flutter/material.dart';
import '../memory/project_book.dart';
import '../people_vault/people_vault.dart';

class WorkModeButton extends StatelessWidget {
  const WorkModeButton(this.book, {super.key});
  final ProjectBook book;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (context, _) => TextButton.icon(
      icon: Icon(book.workMode ? Icons.work : Icons.work_off_outlined),
      label: Text(book.workMode ? '工作模式 · 开' : '工作模式 · 关'),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (ctx) => ListenableBuilder(
          listenable: book,
          builder: (context, _) {
            final projects = {
              ...book.visible.map((m) => m.project),
              ...book.workProjects,
            }..remove('');
            return AlertDialog(
              title: const Text('工作模式'),
              content: SizedBox(
                width: 420,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    SwitchListTile(
                      title: const Text('允许工作提醒'),
                      subtitle: const Text('关闭后仍可主动查看工作小结。生活提醒不受影响。'),
                      value: book.workMode,
                      onChanged: book.setWorkMode,
                    ),
                    const Divider(),
                    const Text('勾选工作项目，人物记忆可在归档时单独分类。'),
                    for (final project in projects)
                      CheckboxListTile(
                        title: Text(project),
                        value: book.workProjects.contains(project),
                        onChanged: (value) =>
                            book.setWorkProject(project, value!),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('完成'),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class WorkReview extends StatelessWidget {
  const WorkReview(this.vault, {super.key});
  final PeopleVault vault;
  @override
  Widget build(BuildContext context) {
    final rows = vault.workReview(DateTime.now());
    return AlertDialog(
      title: const Text('工作小结'),
      content: SizedBox(
        width: 500,
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text('按记录日期整理最近七天，同时保留更早未完成的工作承诺。'),
            if (rows.isEmpty) const Text('暂无工作记录'),
            for (final group in ['仍需跟进', '等待对方', '已完成', '已取消', '进展记录']) ...[
              if (rows.any((r) => r['section'] == group))
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    group,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              for (final row in rows.where((r) => r['section'] == group))
                ExpansionTile(
                  title: Text(row['summary']),
                  subtitle: Text(
                    '${row["name"]} · ${DateTime.fromMillisecondsSinceEpoch(row["at"]).toString().split(" ").first} · 事件 #${row["id"]}',
                  ),
                  children: [SelectableText(row['raw'])],
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
