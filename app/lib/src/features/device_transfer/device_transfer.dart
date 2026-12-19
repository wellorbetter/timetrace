import 'dart:convert';
import 'package:flutter/material.dart';
import '../memory/project_book.dart';

String packNotes(Iterable<Moment> selected) => jsonEncode({
  'v': 1,
  'notes': [
    for (final m in selected)
      if (m.isNote && !m.excluded)
        {
          'at': m.start.toUtc().toIso8601String(),
          'project': m.project,
          'note': m.note,
          'decision': m.decision,
        },
  ],
});

List<Moment> parseNotes(String text) {
  const invalid = FormatException('仅可导入转移笔记生成的内容');
  final data = jsonDecode(text);
  if (data is! Map ||
      data.length != 2 ||
      data['v'] != 1 ||
      data['notes'] is! List) {
    throw invalid;
  }
  final notes = <String, Moment>{};
  for (final row in data['notes']) {
    if (row is! Map ||
        row.length != 4 ||
        row['at'] is! String ||
        row['project'] is! String ||
        row['note'] is! String ||
        row['decision'] is! bool) {
      throw invalid;
    }
    final date = DateTime.parse(row['at']);
    final project = row['project'] as String, note = row['note'] as String;
    if (date.toUtc().toIso8601String() != row['at'] ||
        note.trim().isEmpty ||
        (row['decision'] && project.trim().isEmpty)) {
      throw invalid;
    }
    final m = Moment.quick(
      date,
      project: project,
      note: note,
      decision: row['decision'],
    );
    if (notes.containsKey(m.id)) throw invalid;
    notes[m.id] = m;
  }
  if (notes.isEmpty) throw invalid;
  return notes.values.toList();
}

enum TransferState { fresh, unchanged, protected, conflict }

TransferState compareNote(ProjectBook book, Moment m) {
  final old = book.moments[m.id];
  if (old == null) return TransferState.fresh;
  if (old.excluded || book.steps.containsKey(old.id)) {
    return TransferState.protected;
  }
  if (old.note == m.note &&
      old.project == m.project &&
      old.decision == m.decision) {
    return TransferState.unchanged;
  }
  return TransferState.conflict;
}

int importNotes(ProjectBook book, List<Moment> incoming, Set<String> replace) {
  int added = 0;
  for (final m in incoming) {
    final state = compareNote(book, m);
    if (state == TransferState.fresh ||
        (state == TransferState.conflict && replace.contains(m.id))) {
      book.put(m, assess: false);
      added++;
    }
  }
  return added;
}

class TransferButton extends StatelessWidget {
  const TransferButton(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.swap_horiz),
    label: const Text('转移笔记'),
    onPressed: () {
      final selected = <Moment>{}, replace = <String>{};
      var text = '', error = false, receiving = false;
      List<Moment>? incoming;
      showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: const Text('手动转移 · 仅限随手记'),
            content: SizedBox(
              width: 530,
              height: 385,
              child: Column(
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('选择并预览')),
                      ButtonSegment(value: true, label: Text('接收并核对')),
                    ],
                    selected: {receiving},
                    onSelectionChanged: (v) => update(() {
                      receiving = v.single;
                      incoming = null;
                      replace.clear();
                      text = '';
                      error = false;
                    }),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      children: [
                        if (!receiving) ...[
                          const Text('内容是明文，请核对后自行复制到可信渠道。'),
                          if (selected.isNotEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: SelectableText(packNotes(selected)),
                              ),
                            ),
                          if (!book.visible.any((m) => m.isNote))
                            const Text('还没有可转移的随手记。'),
                          for (final m in book.visible.where((m) => m.isNote))
                            CheckboxListTile(
                              value: selected.contains(m),
                              title: Text(m.note),
                              subtitle: Text('${m.stamp} · ${m.project}'),
                              onChanged: (v) => update(() {
                                if (v == true) {
                                  selected.add(m);
                                } else {
                                  selected.remove(m);
                                }
                              }),
                            ),
                        ] else ...[
                          TextField(
                            maxLines: 3,
                            decoration: InputDecoration(
                              labelText: '粘贴转移内容',
                              errorText: error ? '无法核对，请粘贴完整的笔记数据。' : null,
                            ),
                            onChanged: (v) => update(() {
                              text = v;
                              incoming = null;
                              replace.clear();
                              error = false;
                            }),
                          ),
                          TextButton(
                            onPressed: () => update(() {
                              try {
                                incoming = parseNotes(text);
                              } on FormatException {
                                error = true;
                              }
                            }),
                            child: const Text('核对内容'),
                          ),
                          for (final m in incoming ?? <Moment>[]) ...[
                            ListTile(
                              title: Text(m.note),
                              subtitle: Text(
                                '${m.stamp} · ${m.project}${m.decision ? " · 明确决定" : ""}',
                              ),
                            ),
                            switch (compareNote(book, m)) {
                              TransferState.fresh => const Text('将新增'),
                              TransferState.protected => const Text(
                                '保留本机记录，跳过',
                              ),
                              TransferState.unchanged => const Text('已存在，跳过'),
                              TransferState.conflict => CheckboxListTile(
                                title: const Text('覆盖同一时间的本机笔记'),
                                subtitle: Text(
                                  '本机 · ${book.moments[m.id]!.project} · ${book.moments[m.id]!.note}',
                                ),
                                value: replace.contains(m.id),
                                onChanged: (v) => update(() {
                                  if (v == true) {
                                    replace.add(m.id);
                                  } else {
                                    replace.remove(m.id);
                                  }
                                }),
                              ),
                            },
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭'),
              ),
              if (receiving)
                FilledButton(
                  onPressed: incoming == null
                      ? null
                      : () {
                          final n = importNotes(book, incoming!, replace);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text('已写入 $n 条笔记')));
                        },
                  child: const Text('确认导入'),
                ),
            ],
          ),
        ),
      );
    },
  );
}
