import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../people_vault/people_vault.dart';
import 'export_parser.dart';
import 'import_book.dart';

export 'export_parser.dart';
export 'import_book.dart';

Future<List<Uint8List>?> _pick(ExportKind kind) async {
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: [kind.extension],
    allowMultiple: true,
    withData: true,
  );
  if (result == null) return null;
  return [for (final file in result.files) file.bytes ?? Uint8List(0)];
}

class MemoryImport extends StatefulWidget {
  const MemoryImport(
    this.vault, {
    super.key,
    this.pick = _pick,
    this.onImported,
  });
  final ValueChanged<bool>? onImported;
  final PeopleVault vault;
  final Future<List<Uint8List>?> Function(ExportKind) pick;
  @override
  State<MemoryImport> createState() => _MemoryImportState();
}

class _MemoryImportState extends State<MemoryImport> {
  late final book = ImportBook(widget.vault);
  final previews = <String, SourceText>{};
  final selected = <String>{};
  final search = TextEditingController();
  bool busy = false;
  int target = 0;
  bool work = false;
  String status = '文件只读取一次，不保留路径。请先导出，再选择对应格式。';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load(ExportKind kind) async {
    setState(() => busy = true);
    try {
      final files = await widget.pick(kind);
      if (!mounted || files == null) return;
      var skipped = 0, duplicates = 0;
      final time = DateTime.now();
      for (final bytes in files) {
        try {
          final records = parseExport(kind, bytes, time).toList();
          if (records.isEmpty) skipped++;
          for (final item in records) {
            if (previews.containsKey(item.key) ||
                widget.vault.contains(item.key)) {
              duplicates++;
            } else {
              previews[item.key] = item;
            }
          }
        } on FormatException {
          skipped++;
        }
      }
      status =
          '待选 ${previews.length} 条 · 跳过重复 $duplicates 条 · 无可用文字 $skipped 个文件';
    } on Exception {
      status = '无法打开所选文件，请检查导出格式。';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> undo(int batch) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('撤销这批导入？'),
        content: const Text('会移除这批原文、摘要和索引，保留其他记录与原始文件。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认撤销'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => book.undo(batch));
  }

  @override
  Widget build(BuildContext context) {
    final rows = previews.values
        .where((r) => r.text.contains(search.text.trim()))
        .toList();
    final people = widget.vault.people();
    final batches = book.batches;
    return Scaffold(
      appBar: AppBar(title: const Text('初始化记忆')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(16),
                      sliver: SliverList.list(
                        children: [
                          Text(
                            '选择导出文件',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '长截图分享给手机手记，核对后导出 JSON。三星笔记另存为文本。Telegram 选择单个会话 JSON。WhatsApp 选择不含媒体的聊天文本。',
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final kind in ExportKind.values)
                                OutlinedButton.icon(
                                  onPressed: busy ? null : () => load(kind),
                                  icon: const Icon(Icons.file_open_outlined),
                                  label: Text(
                                    '${kind.label} .${kind.extension}',
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (busy) const LinearProgressIndicator(),
                          Text(status),
                          if (batches.isNotEmpty)
                            ExpansionTile(
                              title: const Text('查看或撤销导入批次'),
                              children: [
                                for (final b in batches)
                                  ListTile(
                                    title: Text(
                                      '${DateTime.fromMicrosecondsSinceEpoch(b.batch)} · ${b.count} 条',
                                    ),
                                    trailing: TextButton(
                                      onPressed: () => undo(b.batch),
                                      child: const Text('撤销这批'),
                                    ),
                                  ),
                              ],
                            ),
                          if (previews.isNotEmpty) ...[
                            TextField(
                              controller: search,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: '按关键词筛选',
                              ),
                            ),
                            Wrap(
                              children: [
                                TextButton(
                                  onPressed: () => setState(
                                    () =>
                                        selected.addAll(rows.map((r) => r.key)),
                                  ),
                                  child: Text('选中筛选结果（${rows.length}）'),
                                ),
                                TextButton(
                                  onPressed: () => setState(selected.clear),
                                  child: const Text('清空选择'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    SliverList.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final item = rows[index];
                        return ExpansionTile(
                          key: ValueKey(item.key),
                          leading: Checkbox(
                            value: selected.contains(item.key),
                            onChanged: (on) => setState(() {
                              if (on == true) {
                                selected.add(item.key);
                              } else {
                                selected.remove(item.key);
                              }
                            }),
                          ),
                          title: Text(
                            item.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text('${item.app} · ${item.at.toLocal()}'),
                          children: [SelectableText(item.text)],
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (previews.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: work,
                        onChanged: (value) => setState(() => work = value!),
                        title: const Text('作为工作记录导入'),
                      ),
                      if (widget.vault.settings['enabled'] == 1)
                        const Text('已开启本机查询，导入内容也可被授权助手读取。'),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButton<int>(
                              isExpanded: true,
                              value: target,
                              items: [
                                if (!people.any((p) => p['id'] == 0))
                                  const DropdownMenuItem(
                                    value: 0,
                                    child: Text('我的笔记'),
                                  ),
                                for (final p in people)
                                  DropdownMenuItem<int>(
                                    value: p['id'],
                                    child: Text(
                                      '${p["name"]} #${p["id"]} · ${p["relation"]}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (n) => setState(() => target = n!),
                            ),
                          ),
                          const SizedBox(width: 12),
                          FilledButton(
                            onPressed: busy || selected.isEmpty
                                ? null
                                : () {
                                    final n = book.commit(
                                      target,
                                      selected.map((k) => previews[k]!),
                                      work: work,
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('已导入 $n 条，可在初始化记忆中撤销'),
                                      ),
                                    );
                                    widget.onImported?.call(work);
                                    Navigator.pop(context, target);
                                  },
                            child: Text('确认导入 ${selected.length} 条'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
