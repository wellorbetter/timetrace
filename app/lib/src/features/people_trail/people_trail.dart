import 'package:flutter/material.dart';
import '../people_vault/people_vault.dart';

/// The trail borrows the open vault. Only load the selected quotation.
class PeopleTrail extends StatefulWidget {
  const PeopleTrail(this.vault, this.person, {required this.work, super.key});
  final PeopleVault vault;
  final int person;
  final bool work;
  @override
  State<PeopleTrail> createState() => _PeopleTrailState();
}

class _PeopleTrailState extends State<PeopleTrail> {
  final scroll = ScrollController();
  int? selected;
  static const extent = 80.0;

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = widget.vault.db;
    final person = db.select('SELECT name,relation FROM people WHERE id=?', [
      widget.person,
    ]).firstOrNull;
    final rows = db.select(
      '''SELECT e.id,e.at,e.summary,e.historical,e.task,e.done,
      d.owner,r.prior FROM scoped_events e LEFT JOIN revisions r ON e.id=r.updated
      LEFT JOIN action_details d ON e.id=d.event
      WHERE e.person=? AND e.work=? ORDER BY e.at DESC,e.id DESC''',
      [widget.person, widget.work],
    );
    final colors = Theme.of(context).colorScheme;
    final relation = person?['relation'] as String? ?? '';
    final header = AppBar(title: Text('人物脉络 · ${widget.work ? "工作" : "生活"}'));
    if (person == null || rows.isEmpty) {
      return Scaffold(
        appBar: header,
        body: const Center(child: Text('当前分区暂无事件')),
      );
    }
    final index = rows.indexWhere((e) => e['id'] == selected);
    final i = index < 0 ? 0 : index;
    final row = rows[i];
    final quote = db.select(
      'SELECT app, raw FROM scoped_events WHERE id=? AND person=? AND work=?',
      [row['id'], widget.person, widget.work],
    ).single;
    final old = rows.indexWhere((e) => e['id'] == row['prior']);
    final updated = rows.indexWhere((e) => e['prior'] == row['id']);
    void select(int n) {
      setState(() => selected = rows[n]['id']);
      scroll.jumpTo(
        (n * extent - extent).clamp(0.0, scroll.position.maxScrollExtent),
      );
    }

    String status(Map<String, dynamic> e) {
      if (e['historical'] == 1) return '已替代';
      if (e['owner'] == 'cancelled') return '已取消';
      if (e['task'] == 0) return '记录';
      return e['done'] == 1 ? '已完成' : '待完成';
    }

    String time(int at) =>
        DateTime.fromMillisecondsSinceEpoch(at).toString().substring(0, 16);
    final timeline = ListView.builder(
      controller: scroll,
      itemExtent: extent,
      itemCount: rows.length,
      itemBuilder: (context, n) {
        final item = rows[n];
        final active = i == n;
        return Material(
          color: active ? colors.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () => setState(() => selected = item['id']),
            child: Row(
              children: [
                SizedBox(
                  width: 40,
                  child: Column(
                    children: [
                      Expanded(
                        child: VerticalDivider(
                          color: n == 0
                              ? Colors.transparent
                              : colors.outlineVariant,
                        ),
                      ),
                      Icon(
                        active
                            ? Icons.radio_button_checked
                            : Icons.circle_outlined,
                        size: 17,
                        color: colors.primary,
                      ),
                      Expanded(
                        child: VerticalDivider(
                          color: n == rows.length - 1
                              ? Colors.transparent
                              : colors.outlineVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${time(item["at"])} · ${status(item)}',
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        item['summary'],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    final detail = Card(
      child: ListView(
        key: ValueKey(row['id']),
        padding: const EdgeInsets.all(18),
        children: [
          Text(row['summary'], style: Theme.of(context).textTheme.titleLarge),
          Text('${quote["app"]} · ${time(row["at"])} · ${status(row)}'),
          const Divider(height: 32),
          const Text('引用原文'),
          SelectableText(quote['raw']),
          const SizedBox(height: 14),
          Wrap(
            children: [
              if (old >= 0)
                TextButton(
                  onPressed: () => select(old),
                  child: const Text('查看原约定'),
                ),
              if (updated >= 0)
                TextButton(
                  onPressed: () => select(updated),
                  child: const Text('查看变更'),
                ),
            ],
          ),
          if (rows.length > 1) const Text('相邻记录 · 同一人物与分区'),
          for (final n in [i + 1, i - 1])
            if (n >= 0 && n < rows.length)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(rows[n]['summary']),
                subtitle: Text(time(rows[n]['at'])),
                onTap: () => select(n),
              ),
        ],
      ),
    );
    return Scaffold(
      appBar: header,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '我  ──  ${relation.isEmpty ? "关系未标注" : relation}  ──  ${person["name"]}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, size) => Flex(
                    direction: size.maxWidth > 680
                        ? Axis.horizontal
                        : Axis.vertical,
                    children: [
                      Expanded(child: timeline),
                      const SizedBox(width: 12, height: 12),
                      Expanded(child: detail),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
