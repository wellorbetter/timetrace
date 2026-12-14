import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../feed/domain/activity_run.dart';
import 'project_book.dart';

class QuickNoteButton extends ConsumerWidget {
  const QuickNoteButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: '随手记一句',
    icon: const Icon(Icons.note_add_outlined),
    onPressed: () async {
      final book = ref.read(projectBookProvider);
      final seed = Moment.quick(DateTime.now().toUtc());
      await editMoment(context, book, seed);
      if (context.mounted && book.moments.containsKey(seed.id)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已保存，可在「项目与决定」中找回。')));
      }
    },
  );
}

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
        final seed = Moment(run.start, run.end, app, suggestion ?? '', '');
        final saved = book.moments[seed.id];
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.bookmark_add_outlined, size: 16),
            label: Text(
              saved == null
                  ? (suggestion == null ? '标注项目' : '别名匹配 · $suggestion')
                  : saved.excluded
                  ? '已排除 · 修改'
                  : '${saved.project} · ${saved.note}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: () => editMoment(
              context,
              book,
              saved ?? seed,
              matched: saved == null && suggestion != null,
            ),
          ),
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
