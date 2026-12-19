import 'package:flutter/material.dart';

import '../memory/moment_editor.dart';
import '../context_search/context_search.dart';
import '../memory/event_diary.dart';
import '../preferences/preferences.dart';
import '../memory/project_book.dart';
import '../memory/follow_up.dart';
import '../memory_finder/memory_finder.dart';

typedef Citation = ({Moment source, String text});

List<Citation> askBook(
  ProjectBook book,
  String query,
  DateTime now, {
  bool broad = false,
}) {
  final q = normalizeConcepts(query.trim());
  if (q.isEmpty) return [];
  final day = DateTime(now.year, now.month, now.day);
  DateTime offset(int n) => DateTime(day.year, day.month, day.day + n);
  final monday = 1 - day.weekday;
  final (start, end) = q.contains('上周')
      ? (offset(monday - 7), offset(monday))
      : q.contains('本周') || q.contains('这周')
      ? (offset(monday), offset(1))
      : q.contains('昨天')
      ? (offset(-1), day)
      : q.contains('今天')
      ? (day, offset(1))
      : q.contains('最近')
      ? (offset(-6), offset(1))
      : (null, null);
  final steps = RegExp('下一步|待办|接下来').hasMatch(q);
  final reason = RegExp('为什么|原因').hasMatch(q);
  final decision = RegExp('决定|决策').hasMatch(q);
  final term = q.replaceAll(
    RegExp(
      r'上周|本周|这周|昨天|今天|最近|下一步|待办|接下来|为什么|原因|决定|决策|做了|什么|我们|我|有哪些|哪些|怎么|项目|的|[了要呢吗有是做？?，。、\s]',
    ),
    '',
  );
  final hits = <Citation>[];
  final records = EventDiary(book, start ?? DateTime(1), end ?? offset(1));
  final named = broad
      ? book.visible
            .map((m) => m.project)
            .where((p) => p.isNotEmpty && q.contains(normalizeConcepts(p)))
            .toSet()
            .toList()
      : <String>[];
  named.sort((a, b) => b.length.compareTo(a.length));
  for (final m in records.rows.reversed) {
    if (!broad &&
        term.isNotEmpty &&
        ![
          m.project,
          m.note,
          m.app,
        ].any((s) => normalizeConcepts(s).replaceAll(' ', '').contains(term))) {
      continue;
    }
    if (named.isNotEmpty && m.project != named.first) continue;
    if (decision && !m.decision) continue;
    final step = book.steps[m.id];
    if (steps &&
        (step == null ||
            step.status != FollowStatus.active ||
            !step.until.isAfter(now))) {
      continue;
    }
    final text = steps ? step!.action : m.note;
    if (text.isEmpty || (reason && !RegExp('因为|为了|原因|由于').hasMatch(text))) {
      continue;
    }
    hits.add((source: m, text: text));
  }
  return hits;
}

class AskButton extends StatelessWidget {
  const AskButton(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.question_answer_outlined),
    label: const Text('问记忆'),
    onPressed: () {
      String query = '';
      var scope = RecallScope();
      List<Moment>? ranked;
      bool busy = false, work = false;
      String submitted = '';
      int turn = 0;
      showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('问本机记忆'),
            content: SizedBox(
              width: 500,
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    autofocus: true,
                    key: ValueKey(turn),
                    onChanged: (q) => update(() {
                      query = q;
                      submitted = '';
                      ranked = null;
                    }),
                    onSubmitted: (q) => update(() {
                      scope.resolve(book, q, remember: true);
                      submitted = q.trim();
                    }),
                    decoration: InputDecoration(
                      hintText: '回车同时查找人物与笔记，例如“看展”',
                      suffixIcon: IconButton(
                        tooltip: '查找所有来源',
                        onPressed: () => update(() => submitted = query.trim()),
                        icon: const Icon(Icons.search),
                      ),
                    ),
                  ),
                  Wrap(
                    children: [
                      ChoiceChip(
                        label: const Text('生活'),
                        selected: !work,
                        onSelected: (_) => update(() {
                          work = false;
                          ranked = null;
                          scope = RecallScope();
                        }),
                      ),
                      ChoiceChip(
                        label: const Text('工作'),
                        selected: work,
                        onSelected: (_) => update(() {
                          work = true;
                          ranked = null;
                          scope = RecallScope();
                        }),
                      ),
                      TextButton(
                        onPressed: () => update(() {
                          turn++;
                          query = '';
                          submitted = '';
                          ranked = null;
                          scope = RecallScope();
                          work = false;
                        }),
                        child: const Text('清空上下文'),
                      ),
                      TextButton(
                        onPressed: busy || query.trim().isEmpty
                            ? null
                            : () async {
                                final text = query;
                                final pool =
                                    askBook(
                                          book,
                                          scope.resolve(book, query),
                                          DateTime.now(),
                                          broad: true,
                                        )
                                        .where(
                                          (h) =>
                                              book.workProjects.contains(
                                                h.source.project,
                                              ) ==
                                              work,
                                        )
                                        .take(40)
                                        .toList();
                                if (pool.isEmpty) {
                                  update(() => ranked = []);
                                  return;
                                }
                                update(() => busy = true);
                                try {
                                  final indices = await previewSearch(context, [
                                    query,
                                    ...pool.map((h) => h.text),
                                  ]);
                                  if (indices != null &&
                                      context.mounted &&
                                      text == query) {
                                    ranked = [
                                      for (final i in indices) pool[i].source,
                                    ];
                                  }
                                } on Exception {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('本机向量服务暂不可用，保留关键词结果。'),
                                      ),
                                    );
                                  }
                                } finally {
                                  if (context.mounted) {
                                    update(() => busy = false);
                                  }
                                }
                              },
                        child: Text(busy ? '检索中…' : '语义匹配'),
                      ),
                    ],
                  ),
                  Text(
                    '回车记住范围 · ${scope.period} ${scope.project}${ranked == null ? "" : " · 语义相关"}',
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: book,
                      builder: (context, _) {
                        if (query.trim().isEmpty) {
                          return const Text('可以问今天、昨天、上周、本周或最近的决定、原因和下一步。');
                        }
                        if (RegExp('偏好|常用项目').hasMatch(query)) {
                          final answers = preferenceAnswers(book, query);
                          if (answers.isEmpty) return const Text('没有已确认的相关偏好。');
                          return ListView(
                            children: [
                              for (final answer in answers)
                                ListTile(title: Text(answer)),
                              PreferencesButton(book),
                            ],
                          );
                        }
                        final hits = askBook(
                          book,
                          scope.resolve(book, query),
                          DateTime.now(),
                          broad: ranked != null,
                        );
                        hits.removeWhere(
                          (h) =>
                              book.workProjects.contains(h.source.project) !=
                              work,
                        );
                        if (ranked != null) {
                          hits.removeWhere((h) => !ranked!.contains(h.source));
                          hits.sort(
                            (a, b) => ranked!
                                .indexOf(a.source)
                                .compareTo(ranked!.indexOf(b.source)),
                          );
                        }
                        return ListView(
                          children: [
                            if (submitted.isNotEmpty)
                              EvidencePanel(book, query: submitted, work: work),
                            if (hits.isEmpty)
                              Text(
                                RegExp('为什么|原因').hasMatch(query)
                                    ? '没有记录明确写出原因。'
                                    : '项目笔记未命中。',
                              ),
                            for (final hit in hits)
                              ListTile(
                                title: Text(hit.text),
                                subtitle: Text(
                                  '${hit.source.stamp} · ${hit.source.project}',
                                ),
                                trailing: const Icon(Icons.open_in_new),
                                onTap: () =>
                                    editMoment(context, book, hit.source),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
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
    },
  );
}
