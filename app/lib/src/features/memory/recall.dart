import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../browsing/providers/browsing_provider.dart';
import 'moment_editor.dart';
import 'follow_controls.dart';
import 'project_book.dart';
import '../quick_note/quick_note.dart';
import '../weekly_review/weekly_review.dart';
import '../follow_center/follow_center.dart';

class RecallButton extends ConsumerWidget {
  const RecallButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: '找回项目与决定',
    icon: const Icon(Icons.manage_search_rounded),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => const RecallDialog(),
    ),
  );
}

class RecallDialog extends ConsumerStatefulWidget {
  const RecallDialog({super.key});
  @override
  ConsumerState<RecallDialog> createState() => _RecallState();
}

class _RecallState extends ConsumerState<RecallDialog> {
  var query = '';
  @override
  Widget build(BuildContext context) {
    final book = ref.watch(projectBookProvider);
    return AlertDialog(
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('项目与决定'),
          TextButton.icon(
            icon: const Icon(Icons.task_alt_rounded, size: 18),
            label: const Text('跟进与授权'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const FollowCenter(),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.date_range_outlined, size: 18),
            label: const Text('七天回顾'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => WeeklyReview(book),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 580,
        height: 520,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '搜索项目、关键词、应用或日期',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListenableBuilder(
                listenable: book,
                builder: (context, _) {
                  final rows = book.search(query);
                  if (rows.isEmpty) {
                    return Center(
                      child: query.trim().isNotEmpty
                          ? const Text('没有匹配的项目或记录。')
                          : const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('记下今天的决定，下次回来接着做。'),
                                QuickNoteButton(),
                              ],
                            ),
                    );
                  }
                  return ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final m = rows[i];
                      final drafts = book.links.values
                          .where((ids) => ids.contains(m.id))
                          .length;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                m.project.isEmpty ? '未归类' : m.project,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (m.isNote)
                                Text('随手记 · ${m.stamp}')
                              else
                                Text(
                                  '活动记录 · ${m.stamp} – ${m.end.toLocal().toString().substring(11, 19)} · ${m.app}',
                                ),
                              if (m.note.isNotEmpty)
                                SelectableText('本人补充　${m.note}'),
                              if (m.decision)
                                Text(
                                  book.latest[m.project] == m.id
                                      ? '当前决定'
                                      : book.dirty.contains(m.project)
                                      ? '明确决定 · 等待整理'
                                      : '历史决定',
                                ),
                              if (book.repeated.contains(m.project) &&
                                  rows.indexWhere(
                                        (r) => r.project == m.project,
                                      ) ==
                                      i)
                                if (book.reviewed[m.project] == true)
                                  const Text('已确认为常用项目')
                                else if (book.reviewed[m.project] == null)
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      const Text('多天有活动，设为常用项目？'),
                                      for (final yes in [true, false])
                                        TextButton(
                                          onPressed: () {
                                            book.reviewed[m.project] = yes;
                                            book.save();
                                          },
                                          child: Text(yes ? '确认' : '忽略'),
                                        ),
                                    ],
                                  ),
                              if (m.project.isNotEmpty) FollowControls(book, m),
                              if (drafts > 0)
                                Text('曾用于 $drafts 份日记候选。生成文本不作为事实依据。'),
                              Wrap(
                                children: [
                                  TextButton(
                                    onPressed: () {
                                      ref
                                          .read(dashboardRangeProvider.notifier)
                                          .selectDay(m.start.toLocal());
                                      Navigator.pop(context);
                                    },
                                    child: const Text('回到当天'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        editMoment(context, book, m),
                                    child: const Text('修正'),
                                  ),
                                  TextButton(
                                    onPressed: () async {
                                      final yes = await showDialog<bool>(
                                        context: context,
                                        builder: (c) => AlertDialog(
                                          title: const Text('删除这条记忆？'),
                                          content: const Text(
                                            '删除项目标注与本人补充，停止相关跟进。活动统计和正式日记保留。可在记忆页的管理中另行清理相关候选。',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(c),
                                              child: const Text('保留'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, true),
                                              child: const Text('删除记忆'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (yes == true) book.forget(m.id);
                                    },
                                    child: const Text('删除'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: book.organize, child: const Text('立即整理')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
