import 'package:flutter/material.dart';

import '../memory/event_diary.dart';
import '../memory/follow_up.dart';
import '../memory/moment_editor.dart';
import '../memory/project_book.dart';

class ProjectWeek {
  ProjectWeek(this.name);
  final String name;
  final moments = <Moment>[];
  final next = <FollowUp>[];
  Moment? get decision =>
      moments.where((m) => m.decision && m.note.isNotEmpty).firstOrNull;

  static List<ProjectWeek> recent(ProjectBook book, DateTime now) {
    final today = now.toLocal();
    final start = DateTime(today.year, today.month, today.day - 6);
    final end = DateTime(today.year, today.month, today.day + 1);
    final groups = <String, ProjectWeek>{};
    for (final m in EventDiary(book, start, end).rows.reversed) {
      final group = groups.putIfAbsent(m.project, () => ProjectWeek(m.project));
      group.moments.add(m);
      final step = book.steps[m.id];
      if (step != null && book.eligible(step, now)) {
        group.next.add(step);
      }
    }
    bool preferred(ProjectWeek g) =>
        book.repeated.contains(g.name) && book.reviewed[g.name] == true;
    return [
      ...groups.values.where(preferred),
      ...groups.values.where((g) => !preferred(g)),
    ];
  }
}

class WeeklyReview extends StatelessWidget {
  const WeeklyReview(this.book, {super.key});
  final ProjectBook book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('七天回顾'),
      content: SizedBox(
        width: 560,
        height: 460,
        child: ListenableBuilder(
          listenable: book,
          builder: (context, _) {
            final now = DateTime.now();
            final groups = ProjectWeek.recent(book, now);
            if (groups.isEmpty) {
              return const Center(child: Text('近七天还没有可回顾的标注或随手记。'));
            }
            final count = groups.fold<int>(0, (n, g) => n + g.moments.length);
            final tasks = groups.fold<int>(0, (n, g) => n + g.next.length);
            final start = DateTime(now.year, now.month, now.day - 6);
            final format = MaterialLocalizations.of(context);
            return ListView(
              children: [
                Text(
                  '${format.formatShortDate(start)} – ${format.formatShortDate(now)}',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '$count 条记录 · $tasks 条可继续的跟进',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final group in groups)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                group.name.isEmpty ? '未归类' : group.name,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              if (group.decision case final Moment decision)
                                Text('最近决定 · ${decision.note}')
                              else if (group.moments.first.note.isNotEmpty)
                                Text('最近补充 · ${group.moments.first.note}'),
                              for (final step in group.next)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '下一步 · ${step.action}',
                                    style: TextStyle(
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ExpansionTile(
                          key: ValueKey(group.name),
                          title: Text('查看 ${group.moments.length} 条来源'),
                          children: [
                            for (final m in group.moments)
                              ListTile(
                                title: Text(m.note.isEmpty ? m.app : m.note),
                                subtitle: Text(
                                  '${m.stamp} · ${m.isNote ? "随手记" : m.app}${m.decision ? " · 明确决定" : ""}',
                                ),
                                trailing: const Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                ),
                                onTap: () => editMoment(context, book, m),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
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
