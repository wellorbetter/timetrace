import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../browsing/models/feed_fragment.dart';
import '../browsing/providers/feed_projection_provider.dart';
import '../first_visit/first_visit.dart';
import '../memory/project_book.dart';

class ActivityEvent {
  ActivityEvent(this.rows);
  final List<Moment> rows;
  String get project =>
      rows.map((r) => r.project).toSet().length == 1 ? rows.first.project : '';
  String get apps => rows.map((r) => r.app).toSet().join('、');
  String get title => project.isEmpty ? '使用 $apps' : '推进 $project';
  bool joins(ActivityEvent other) =>
      rows.last.end == other.rows.first.start &&
      rows.first.stamp.substring(0, 10) ==
          other.rows.last.stamp.substring(0, 10);
  Moment save(ProjectBook book, String text) {
    final m = Moment(
      rows.first.start,
      rows.last.end,
      apps,
      project,
      text.trim(),
    );
    book.sources[m.id] = rows;
    book.put(m, assess: false);
    return m;
  }
}

List<ActivityEvent> eventCandidates(
  ProjectBook book,
  Iterable<FeedFragment> fragments,
) {
  final events = <ActivityEvent>[];
  Moment? last;
  for (final row in fragments) {
    final m = activitySeed(book, row);
    if (m == null) {
      last = null;
      continue;
    }
    final same =
        last != null &&
        last.project == m.project &&
        (m.project.isNotEmpty || last.app == m.app);
    if (same && events.last.joins(ActivityEvent([m]))) {
      events.last.rows.add(m);
    } else {
      events.add(ActivityEvent([m]));
    }
    last = m;
  }
  return events;
}

class ActivityEvents extends ConsumerWidget {
  const ActivityEvents(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projection = ref.watch(feedProjectionProvider).currentProjection;
    if (projection == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final items = eventCandidates(book, projection.fragments);
        if (items.isEmpty) return const SizedBox.shrink();
        return Card(
          child: ListTile(
            title: Text('${items.length} 段活动可整理成记忆'),
            subtitle: Text('最近 · ${items.last.title}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => EventEditor(book, items),
            ),
          ),
        );
      },
    );
  }
}

class EventEditor extends StatefulWidget {
  const EventEditor(this.book, this.events, {super.key});
  final ProjectBook book;
  final List<ActivityEvent> events;
  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  List<ActivityEvent>? previous;
  final titles = <ActivityEvent, String>{};
  void change(int i, int count, List<ActivityEvent> next) {
    setState(() {
      previous = widget.events.toList();
      widget.events.replaceRange(i, i + count, next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.events;
    return AlertDialog(
      title: const Text('核对活动 · 确认后才记录'),
      content: SizedBox(
        width: 510,
        height: 390,
        child: ListView.builder(
          reverse: false,
          itemCount: items.length,
          itemBuilder: (context, index) {
            final i = items.length - 1 - index, e = items[i];
            return Card(
              key: ObjectKey(e),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      initialValue: titles[e] ?? e.title,
                      onChanged: (s) => titles[e] = s.trim(),
                      decoration: const InputDecoration(labelText: '事件摘要'),
                    ),
                    ExpansionTile(
                      title: Text(
                        '${e.rows.first.stamp} · ${e.rows.length} 段依据',
                      ),
                      children: [
                        for (final row in e.rows)
                          ListTile(
                            title: Text(
                              '${row.stamp} – ${row.end.toLocal().toString().substring(11, 16)} · ${row.app}',
                            ),
                          ),
                      ],
                    ),
                    Wrap(
                      children: [
                        if (e.rows.length > 1)
                          TextButton(
                            onPressed: () => change(i, 1, [
                              for (final m in e.rows) ActivityEvent([m]),
                            ]),
                            child: const Text('按时段拆分'),
                          ),
                        if (i > 0 && items[i - 1].joins(e))
                          TextButton(
                            onPressed: () => change(i - 1, 2, [
                              ActivityEvent([...items[i - 1].rows, ...e.rows]),
                            ]),
                            child: const Text('与前一段合并'),
                          ),
                        TextButton(
                          onPressed: () => change(i, 1, []),
                          child: const Text('本次忽略'),
                        ),
                        FilledButton.tonal(
                          onPressed: () {
                            final title = titles[e] ?? e.title;
                            e.save(
                              widget.book,
                              title.isEmpty ? e.title : title,
                            );
                            setState(() {
                              previous = null;
                              items.removeAt(i);
                            });
                          },
                          child: const Text('确认记录'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: previous == null
              ? null
              : () => setState(() {
                  items
                    ..clear()
                    ..addAll(previous!);
                  previous = null;
                }),
          child: const Text('撤销调整'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
