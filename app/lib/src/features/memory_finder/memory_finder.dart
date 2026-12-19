import 'dart:io';
import 'package:flutter/material.dart';
import 'package:sqlite3/sqlite3.dart' as sql;
import '../memory/project_book.dart';
import '../people_history/people_history.dart';
import '../people_vault/people_vault.dart';

/// Current evidence only. A history query must opt in to replaced events.
List<sql.Row> findMemories(
  PeopleVault v,
  String query, {
  required bool work,
  bool agenda = false,
}) {
  final tasks = agenda || RegExp('待办|答应|承诺|忘了|漏掉|准备|要带|没做').hasMatch(query);
  final history = !tasks && RegExp('改期历史|变更历史|原来').hasMatch(query);
  final text = query.replaceAll(
    RegExp(
      r'我答应过谁|我还有什么|我答应谁|要带什么|有哪些|有没有|什么|周末|最近|待办|承诺|需要|准备|记忆|工作|生活|回忆|改期历史|变更历史|忘了|漏掉|没做|我|吗|还|的|了|[，。？！?\s]',
    ),
    '',
  );
  final terms = <String>{
    if (text.isNotEmpty) text,
    for (int i = 0; i + 1 < text.length && i < 40; i++)
      text.substring(i, i + 2),
  };
  if (!agenda && terms.isEmpty && !tasks && !history) return [];
  final hit = terms.isEmpty
      ? '1'
      : terms
            .map((_) => 'instr(e.raw||e.summary||p.name||p.alias,?)>0')
            .join(' OR ');
  return v.db.select(
    """
    SELECT e.id,e.person,e.summary,e.raw,e.historical,e.at,p.name,d.due,d.owner
    FROM scoped_events e JOIN people p ON p.id=e.person
    LEFT JOIN action_details d ON d.event=e.id
    WHERE e.work=? AND ($hit)
    ${history ? '' : 'AND e.historical=0'}
    ${tasks ? "AND e.task=1 AND e.done=0" : ""}
    ORDER BY d.due IS NULL, d.due, e.at DESC, e.id DESC LIMIT 12
  """,
    [work, ...terms],
  );
}

class EvidencePanel extends StatefulWidget {
  const EvidencePanel(
    this.book, {
    super.key,
    this.query = '',
    this.work = false,
    this.agenda = false,
  });
  final ProjectBook book;
  final String query;
  final bool work, agenda;
  @override
  State<EvidencePanel> createState() => _EvidencePanelState();
}

class _EvidencePanelState extends State<EvidencePanel> {
  PeopleVault? vault;

  @override
  void initState() {
    super.initState();
    final folder = widget.book.file?.parent;
    if (folder == null) return;
    final file = File('${folder.path}/people.sqlite');
    if (!file.existsSync()) return;
    try {
      vault = PeopleVault(sql.sqlite3.open(file.path));
    } on sql.SqliteException {
      vault = null;
    }
  }

  @override
  void dispose() {
    vault?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = vault;
    if (db == null) return const SizedBox.shrink();
    final groups = widget.agenda
        ? [false, if (widget.book.workMode) true]
        : [widget.work];
    final rows = [
      for (final work in groups)
        ...findMemories(db, widget.query, work: work, agenda: widget.agenda),
    ];
    final pending = widget.agenda
        ? db.db
                  .select(
                    """
      SELECT (SELECT count(*) FROM saved_inbox WHERE work<=?) +
        (SELECT count(*) FROM review_queue q JOIN scoped_events e ON q.event=e.id
          WHERE e.work<=? AND e.historical=0) AS total
    """,
                    [widget.book.workMode, widget.book.workMode],
                  )
                  .single['total']
              as int
        : 0;
    if (rows.isEmpty && pending == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rows.isNotEmpty)
          Text(
            widget.agenda ? '要准备的事' : '人物与导入记录',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        for (final r in rows)
          ExpansionTile(
            key: ValueKey(r['id']),
            title: Text('${r["name"]} · ${r["summary"]}'),
            subtitle: Text(
              '${r["historical"] == 1 ? "已替代 · " : ""}事件 #${r["id"]} · ${r["due"] == null ? "记录" : "约定"} ${DateTime.fromMillisecondsSinceEpoch(r["due"] ?? r["at"]).toString().substring(0, 16)}',
            ),
            children: [SelectableText(r['raw'])],
          ),
        if (pending > 0)
          TextButton(
            onPressed: () async {
              await openPeople(context);
              if (mounted) setState(() {});
            },
            child: Text('还有 $pending 条待核对 · 打开收件箱'),
          ),
      ],
    );
  }
}
