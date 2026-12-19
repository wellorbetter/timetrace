import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../feed/domain/activity_run.dart';
import 'project_book.dart';

class NoteAction extends ConsumerWidget {
  const NoteAction(this.run, {super.key});
  final ActivityRun run;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(projectBookProvider);
    final app = run.fragment.appDisplayName!;
    final title = run.fragment.windowDisplayName ?? '';
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final suggestion = book.match(app, title);
        // A display bucket clips a run. Keep saved intervals and their IDs intact.
        final saved =
            book.moments.values
                .where(
                  (m) =>
                      m.app == app &&
                      m.start.isBefore(m.end) &&
                      m.start.isBefore(run.end) &&
                      m.end.isAfter(run.start),
                )
                .toList()
              ..sort((a, b) => a.start.compareTo(b.start));
        final parts = <Moment>[];
        var cursor = run.start;
        void gap(DateTime until) {
          if (cursor.isBefore(until)) {
            parts.add(Moment(cursor, until, app, suggestion ?? '', ''));
          }
        }

        for (final mark in saved) {
          gap(mark.start);
          parts.add(mark);
          if (mark.end.isAfter(cursor)) cursor = mark.end;
        }
        gap(run.end);

        Widget button(Moment part) {
          final existing = book.moments[part.id];
          if (existing != null && existing.app != app) {
            return const Text('时段与其他应用的标注重叠');
          }
          final label = existing == null
              ? (suggestion == null ? '标注项目' : '别名匹配 · $suggestion')
              : part.excluded
              ? '已排除 · 修改'
              : '${part.project} · ${part.note}';
          return TextButton.icon(
            icon: const Icon(Icons.bookmark_add_outlined, size: 16),
            label: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (parts.length > 1 ||
                    part.start != run.start ||
                    part.end != run.end)
                  Text(
                    '${part.start.toLocal().toString().substring(11, 19)} – ${part.end.toLocal().toString().substring(11, 19)}',
                  ),
                Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
            onPressed: () => editMoment(
              context,
              book,
              part,
              matched: existing == null && suggestion != null,
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [for (final part in parts) button(part)],
        );
      },
    );
  }
}

Future<void> editMoment(
  BuildContext context,
  ProjectBook book,
  Moment m, {
  bool matched = false,
}) async {
  var project = m.project, note = m.note, alias = '';
  var excluded = m.excluded, decision = m.decision;
  final rules = book.aliases.where((r) => r.app == m.app).toSet();
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(m.isNote ? '随手记一句' : '这段时间做了什么？'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (m.isNote)
                  Text('${m.stamp} · 手写记录，不计入使用时长。')
                else
                  Text(
                    '${m.stamp} – ${m.end.toLocal().toString().substring(11, 19)} · ${m.app}',
                  ),
                if (matched) const Text('依据当前应用的本机窗口别名匹配。可手动改正。'),
                TextFormField(
                  initialValue: project,
                  decoration: const InputDecoration(labelText: '项目'),
                  onChanged: (v) => update(() => project = v.trim()),
                ),
                TextFormField(
                  initialValue: note,
                  autofocus: m.isNote,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: '本人补充或决定'),
                  onChanged: (v) => update(() => note = v.trim()),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: decision,
                  onChanged: project.isEmpty
                      ? null
                      : (v) => update(() => decision = v!),
                  title: const Text('标为这个项目的明确决定'),
                ),
                if (!m.isNote)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: excluded,
                    onChanged: (v) => update(() => excluded = v!),
                    title: const Text('从回顾、检索与跟进中排除'),
                  ),
                if (!m.isNote)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('本机识别 · ${m.app}'),
                    subtitle: Text(
                      rules.isEmpty ? '未开启' : '已授权 ${rules.length} 条别名',
                    ),
                    children: [
                      for (final r in rules)
                        ListTile(
                          title: Text('${r.alias} → ${r.project}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => update(() => rules.remove(r)),
                          ),
                        ),
                      TextField(
                        decoration: const InputDecoration(
                          labelText: '添加窗口别名，仅此应用',
                          helperText: '留空不新增。保存后授权本机匹配，不发送标题。',
                        ),
                        onChanged: (v) => alias = v.trim(),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: m.isNote && note.isEmpty
                ? null
                : () {
                    if (!m.isNote) {
                      book.aliases.removeWhere((r) => r.app == m.app);
                      book.aliases.addAll(rules);
                      if (alias.isNotEmpty && project.isNotEmpty) {
                        book.aliases.add((
                          app: m.app,
                          alias: alias,
                          project: project,
                        ));
                      }
                    }
                    book.put(
                      Moment(
                        m.start,
                        m.end,
                        m.app,
                        project,
                        note,
                        excluded: excluded,
                        decision: decision && project.isNotEmpty,
                      ),
                    );
                    Navigator.pop(context);
                  },
            child: const Text('保存在本机'),
          ),
        ],
      ),
    ),
  );
}
