import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bridge/accounting.dart';
import '../browsing/models/feed_fragment.dart';
import '../browsing/providers/feed_projection_provider.dart';
import '../memory/project_book.dart';

Iterable<Moment> suggestions(
  ProjectBook book,
  Iterable<FeedFragment> rows,
) sync* {
  if (book.aliases.isEmpty) return;
  for (final row in rows) {
    final app = row.appDisplayName, title = row.windowDisplayName;
    if (row.state != AccountingStateDto.active ||
        app == null ||
        title == null) {
      continue;
    }
    final project = book.match(app, title);
    if (project == null) continue;
    final start = row.visibleStartUtc, end = row.visibleEndUtc;
    if (book.moments.values.any(
      (m) => !m.isNote && m.start.isBefore(end) && m.end.isAfter(start),
    )) {
      continue;
    }
    yield Moment(start, end, app, project, '');
  }
}

class ProjectSuggestions extends ConsumerWidget {
  const ProjectSuggestions(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projection = ref.watch(feedProjectionProvider).currentProjection;
    if (projection == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final items = suggestions(
          book,
          projection.fragments.reversed,
        ).take(3).toList();
        if (items.isEmpty) return const SizedBox.shrink();
        return Card(
          child: ExpansionTile(
            title: const Text('项目建议 · 待确认'),
            subtitle: const Text('来自已授权的应用别名，每次显示最近三条'),
            children: [
              for (final m in items)
                ListTile(
                  title: Text(m.project),
                  subtitle: Text('${m.stamp} · ${m.app} 的别名匹配'),
                  trailing: TextButton(
                    onPressed: () => book.put(m),
                    child: const Text('确认标注'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
