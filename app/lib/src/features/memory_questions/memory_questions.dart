import 'package:flutter/material.dart';

import '../memory/moment_editor.dart';
import '../memory/event_diary.dart';
import '../preferences/preferences.dart';
import '../memory/project_book.dart';
import '../memory/follow_up.dart';

typedef Citation = ({Moment source, String text});

List<Citation> askBook(ProjectBook book, String query, DateTime now) {
  final q = query.trim().toLowerCase();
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
  for (final m in records.rows.reversed) {
    if (term.isNotEmpty &&
        ![
          m.project,
          m.note,
          m.app,
        ].any((s) => s.toLowerCase().replaceAll(' ', '').contains(term))) {
      continue;
    }
    if (decision && !m.decision) continue;
    final step = book.steps[m.id];
    if (steps && (step == null || step.status != FollowStatus.active || !step.until.isAfter(now))) continue;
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
      showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('问本机记忆'),
            content: SizedBox(
              width: 500,
              height: 360,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (q) => update(() => query = q),
                    decoration: const InputDecoration(
                      hintText: '上周相册项目做了什么决定？',
                    ),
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
                        final hits = askBook(book, query, DateTime.now());
                        if (hits.isEmpty) {
                          return Text(
                            RegExp('为什么|原因').hasMatch(query)
                                ? '没有记录明确写出原因。'
                                : '没有找到可引用的记录。',
                          );
                        }
                        return ListView.builder(
                          itemCount: hits.length,
                          itemBuilder: (context, i) {
                            final hit = hits[i];
                            return ListTile(
                              title: Text(hit.text),
                              subtitle: Text(
                                '${hit.source.stamp} · ${hit.source.project}',
                              ),
                              trailing: const Icon(Icons.open_in_new),
                              onTap: () =>
                                  editMoment(context, book, hit.source),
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
