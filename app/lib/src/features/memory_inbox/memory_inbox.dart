import 'package:flutter/material.dart' hide Row;
import 'package:sqlite3/sqlite3.dart' show Row;
import '../people_vault/people_vault.dart';
import '../local_jev/local_jev.dart';

class MemoryInbox {
  MemoryInbox(this.vault);
  final PeopleVault vault;

  void keep(SourceText source, bool work) =>
      vault.db.execute('INSERT OR REPLACE INTO saved_inbox VALUES(?,?,?,?,?)', [
        source.key,
        source.app,
        source.at.millisecondsSinceEpoch,
        source.text,
        work,
      ]);

  List<Row> saved(bool work) => vault.db.select(
    'SELECT * FROM saved_inbox WHERE work=? ORDER BY at DESC',
    [work],
  );

  List<Row> imported(bool work) => vault.db.select(
    '''SELECT e.*,p.name FROM review_queue q JOIN scoped_events e ON e.id=q.event
       JOIN people p ON p.id=e.person WHERE e.work=? AND historical=0 ORDER BY e.at DESC LIMIT 30''',
    [work],
  );

  void discard(String key) =>
      vault.db.execute('DELETE FROM saved_inbox WHERE source=?', [key]);
  void dismiss(int event) =>
      vault.db.execute('DELETE FROM review_queue WHERE event=?', [event]);

  static SourceText source(Row row) => SourceText(
    row['source'],
    row['app'],
    DateTime.fromMillisecondsSinceEpoch(row['at']),
    row['raw'],
  );
}

extension ActionTitle on Responsibility {
  String get title => switch (this) {
    Responsibility.self => '我来办',
    Responsibility.other => '等待对方',
    Responsibility.cancelled => '已取消',
    Responsibility.none => '只记录',
  };
}

class ActionFields extends StatelessWidget {
  const ActionFields(this.owner, this.due, this.changed, {super.key});
  final Responsibility owner;
  final DateTime? due;
  final void Function(Responsibility, DateTime?) changed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 6,
        children: [
          for (final value in Responsibility.values)
            ChoiceChip(
              label: Text(value.title),
              selected: owner == value,
              onSelected: (_) =>
                  changed(value, value == Responsibility.self ? due : null),
            ),
        ],
      ),
      if (owner == Responsibility.self)
        Wrap(
          children: [
            TextButton.icon(
              icon: const Icon(Icons.event),
              label: Text(
                due == null
                    ? '选择约定时间'
                    : '约定 ${due.toString().substring(0, 16)}',
              ),
              onPressed: () async {
                final now = DateTime.now();
                final day = await showDatePicker(
                  context: context,
                  initialDate: due ?? now,
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999),
                );
                if (!context.mounted || day == null) return;
                final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(due ?? now),
                );
                if (time != null) {
                  changed(
                    owner,
                    DateTime(
                      day.year,
                      day.month,
                      day.day,
                      time.hour,
                      time.minute,
                    ),
                  );
                }
              },
            ),
            if (due != null)
              TextButton(
                onPressed: () => changed(owner, null),
                child: const Text('清除时间'),
              ),
          ],
        ),
    ],
  );
}

Future<void> reviewAction(
  BuildContext context,
  PeopleVault vault,
  Row row,
  LocalJev judge, {
  required bool model,
  bool imported = false,
}) async {
  final item = MemoryInbox.source(row);
  final suggestion = imported
      ? await judge.judge(item, model: model) ?? LocalJev.offline(item)
      : null;
  if (!context.mounted) return;
  var owner =
      suggestion?.owner ??
      Responsibility.values.firstWhere(
        (e) => e.name == row['owner'],
        orElse: () =>
            row['task'] == 1 ? Responsibility.self : Responsibility.none,
      );
  DateTime? due =
      suggestion?.due ??
      (imported || row['due'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['due']));
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: Text(imported ? '核对导入事项' : '更正承诺'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(item.text),
              if (suggestion != null) Text('建议 · ${suggestion.summary}'),
              ActionFields(
                owner,
                due,
                (o, d) => refresh(() {
                  owner = o;
                  due = d;
                }),
              ),
              const Text('只会提醒已确认由我处理的事项。约定时间用于排序。'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('返回'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认'),
          ),
        ],
      ),
    ),
  );
  if (context.mounted && accepted == true) {
    vault.setAction(row['id'], owner, due);
  }
}
