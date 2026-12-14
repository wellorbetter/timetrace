import 'package:flutter/material.dart';
import '../memory/event_diary.dart';
import '../memory/follow_controls.dart';
import '../memory/moment_editor.dart';
import '../memory/project_book.dart';

class ProjectTimeline {
  ProjectTimeline(this.project, this.entries);
  final String project;
  final List<Moment> entries;
  int get days => entries.map((m) => m.stamp.substring(0, 10)).toSet().length;
  Iterable<Moment> get decisions => entries.where((m) => m.decision);
  static List<ProjectTimeline> collect(ProjectBook book, DateTime now) {
    final rows = EventDiary(
      book,
      DateTime(1),
      DateTime(now.year, now.month, now.day + 1),
    ).rows;
    final groups = <String, List<Moment>>{};
    for (final m in rows.reversed) {
      if (m.project.isNotEmpty) (groups[m.project] ??= []).add(m);
    }
    for (final name in book.goals.keys) {
      groups.putIfAbsent(name, () => []);
    }
    return [for (final g in groups.entries) ProjectTimeline(g.key, g.value)];
  }
}

List<Moment> unfinished(ProjectBook book, DateTime now) {
  final start = DateTime(now.year, now.month, now.day - 1),
      end = DateTime(now.year, now.month, now.day);
  return EventDiary(book, start, end).rows.reversed
      .where(
        (m) =>
            m.project.isNotEmpty &&
            !book.steps.containsKey(m.id) &&
            !book.ignored.contains(m.id) &&
            RegExp('待办|明天|下次|下一步|尚未|继续').hasMatch(m.note) &&
            !RegExp('已完成|已取消|不用继续').hasMatch(m.note),
      )
      .toList();
}

class ProjectMemory extends StatelessWidget {
  const ProjectMemory(this.book, this.now, {super.key});
  final ProjectBook book;
  final DateTime now;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (context, _) {
      final next = unfinished(book, now);
      if (next.isEmpty) return const SizedBox.shrink();
      final m = next.first;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '昨天提到 · ${m.project}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(m.note),
              Wrap(
                children: [
                  FollowControls(book, m),
                  TextButton(
                    onPressed: () {
                      book.ignored.add(m.id);
                      book.save();
                    },
                    child: const Text('忽略建议'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class ProjectArchive extends StatelessWidget {
  const ProjectArchive(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.timeline),
    label: const Text('项目脉络'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('长期目标与项目脉络'),
        content: SizedBox(
          width: 490,
          height: 410,
          child: ListenableBuilder(
            listenable: book,
            builder: (context, _) {
              final groups = ProjectTimeline.collect(book, DateTime.now());
              if (groups.isEmpty) return const Text('在记录上添加项目，便能看到跨天的变化。');
              return ListView(
                children: [
                  for (final g in groups)
                    ExpansionTile(
                      key: ValueKey(g.project),
                      title: Text(g.project),
                      subtitle: Text(
                        '${g.days} 天有记录 · ${g.decisions.length} 次决定',
                      ),
                      children: [
                        ListTile(
                          title: Text(book.goals[g.project] ?? '写下长期目标'),
                          onTap: () async {
                            var goal = book.goals[g.project] ?? '';
                            final result = await showDialog<String>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(g.project),
                                content: TextFormField(
                                  initialValue: goal,
                                  decoration: const InputDecoration(
                                    labelText: '长期目标',
                                  ),
                                  onChanged: (v) => goal = v.trim(),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('取消'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, ''),
                                    child: const Text('忘记目标'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, goal),
                                    child: const Text('保存'),
                                  ),
                                ],
                              ),
                            );
                            if (result == null) return;
                            if (result.isEmpty) {
                              book.goals.remove(g.project);
                            } else {
                              book.goals[g.project] = result;
                            }
                            book.save();
                          },
                        ),
                        for (final m in g.entries)
                          ListTile(
                            title: Text(m.note.isEmpty ? m.app : m.note),
                            subtitle: Text(
                              '${m.stamp}${m.decision ? (m == g.decisions.first ? " · 最近决定" : " · 历史决定") : ""}',
                            ),
                            onTap: () => editMoment(context, book, m),
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    ),
  );
}
