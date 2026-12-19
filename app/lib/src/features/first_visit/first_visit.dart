import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../bridge/accounting.dart';
import '../browsing/models/feed_fragment.dart';
import '../browsing/providers/feed_projection_provider.dart';
import '../memory/project_book.dart';
import '../memory/moment_editor.dart';
import '../people_history/people_history.dart';

Moment? activitySeed(ProjectBook book, FeedFragment row) {
  final app = row.appDisplayName;
  if (row.state != AccountingStateDto.active || app == null) return null;
  final start = row.visibleStartUtc, end = row.visibleEndUtc;
  if (book.moments.values.any(
    (m) => !m.isNote && m.start.isBefore(end) && m.end.isAfter(start),
  )) {
    return null;
  }
  return Moment(
    start,
    end,
    app,
    book.match(app, row.windowDisplayName ?? '') ?? '',
    '',
  );
}

class FirstVisit extends ConsumerWidget {
  const FirstVisit(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(feedProjectionProvider).currentProjection?.fragments;
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        if (book.moments.isNotEmpty) return const SizedBox.shrink();
        final recent = rows?.reversed
            .map((r) => activitySeed(book, r))
            .whereType<Moment>()
            .firstOrNull;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '从第一条记忆开始',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => openPeople(context, initialize: true),
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('初始化记忆 · 从笔记或聊天导入'),
                ),
                if (recent == null)
                  const Text('点击随手记，留下一句话。可以稍后补充项目和下一步。')
                else ...[
                  Text(
                    '${recent.stamp} · ${recent.app}，活动了 ${recent.end.difference(recent.start).inMinutes} 分钟',
                  ),
                  const Text('为这段活动补充一句话。晚上回顾时，就能从记录接着写。'),
                  TextButton(
                    onPressed: () => editMoment(context, book, recent),
                    child: const Text('标注这段活动'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
