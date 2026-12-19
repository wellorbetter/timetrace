import 'package:flutter/material.dart';
import '../browsing/domain/diary_candidate.dart';
import 'moment_editor.dart';
import 'project_book.dart';

class EventDiary {
  EventDiary(ProjectBook book, this.from, this.to)
    : rows =
          book
              .between(from, to)
              .where(
                (m) =>
                    m.isNote ||
                    !book.moments.values.any(
                      (blocked) =>
                          !blocked.isNote &&
                          blocked.excluded &&
                          blocked.start.isBefore(m.end) &&
                          blocked.end.isAfter(m.start),
                    ),
              )
              .toList()
            ..sort((a, b) => a.start.compareTo(b.start)),
      hasExclusions = book.moments.values.any(
        (m) =>
            !m.isNote &&
            m.excluded &&
            m.start.isBefore(to) &&
            m.end.isAfter(from),
      );
  final DateTime from, to;
  final List<Moment> rows;
  final bool hasExclusions;
  String compose(String summary) => [
    if (!hasExclusions) summary,
    if (hasExclusions && rows.isEmpty) '没有可整理的已标注时段。',
    for (final project in rows.map((m) => m.project).toSet()) ...[
      '### ${project.isEmpty ? "未归类" : project}',
      for (final m in rows.where((m) => m.project == project))
        if (m.isNote)
          '- ${m.stamp} · 随手记　${m.note}'
        else
          '- ${m.stamp} · ${m.app}${m.note.isEmpty ? "" : "  \n  本人补充　${m.note}"}',
    ],
  ].join('\n\n');

  // Summary buckets cannot subtract hidden events. Never send those buckets.
  String forAi(String facts) => hasExclusions
      ? '只整理以下获准时段的活动秒数。${rows.where((m) => !m.isNote).map((m) => (m.end.isAfter(to) ? to : m.end).difference(m.start.isBefore(from) ? from : m.start).inSeconds).join("、")}'
      : facts;
}

class CandidateActions extends StatelessWidget {
  const CandidateActions(
    this.book,
    this.candidate,
    this.duplicate, {
    super.key,
  });
  final ProjectBook book;
  final DiaryCandidate candidate;
  final ValueChanged<String> duplicate;
  @override
  Widget build(BuildContext context) {
    final sources = book.links[candidate.id] ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final id in sources)
          if (book.moments[id] case final Moment m when !m.excluded)
            TextButton(
              onPressed: () => editMoment(context, book, m),
              child: Text('查看当前来源 · ${m.stamp} · ${m.project}'),
            )
          else
            const Text('来源已移除或排除，旧草稿仅作历史记录。'),
        TextButton(
          onPressed: () async {
            var text = candidate.content;
            final copy = await showDialog<String>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('编辑为新草稿'),
                content: SizedBox(
                  width: 480,
                  child: TextFormField(
                    initialValue: text,
                    minLines: 4,
                    maxLines: 10,
                    onChanged: (v) => text = v,
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, text.trim()),
                    child: const Text('保留副本'),
                  ),
                ],
              ),
            );
            if (copy != null && copy.isNotEmpty && context.mounted) {
              duplicate(copy);
            }
          },
          child: const Text('编辑副本'),
        ),
      ],
    );
  }
}
