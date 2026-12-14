import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../browsing/providers/diary_generation_provider.dart';
import '../memory/project_book.dart';

Set<String> linkedDrafts(ProjectBook book, String source) => book.links.entries
    .where((e) => e.value.contains(source))
    .map((e) => e.key)
    .toSet();

class CleanupButton extends ConsumerWidget {
  const CleanupButton(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    icon: const Icon(Icons.delete_outline),
    label: const Text('按来源清理日记候选'),
    onPressed: () async {
      await ref.read(diaryCandidatesProvider.notifier).ensureLoaded();
      if (!context.mounted) return;
      final sources = book.links.values.expand((v) => v).toSet();
      await showDialog<void>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('选择要清理的来源'),
          children: [
            if (sources.isEmpty)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text('没有关联候选。'),
              ),
            for (final id in sources)
              SimpleDialogOption(
                child: Text(
                  '${sourceLabel(book, id)} · ${linkedDrafts(book, id).length} 份候选',
                ),
                onPressed: () async {
                  final ids = linkedDrafts(book, id);
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (dialog) => AlertDialog(
                      title: Text('删除 ${ids.length} 份完整候选？'),
                      content: const Text(
                        '这些候选也可能包含其他来源。将删除所选候选的全部历史版本和关联副本，无法撤销。保留原始记录和正式日记。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: const Text('删除候选'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true || !ctx.mounted) return;
                  String message;
                  try {
                    final deleted = await ref
                        .read(diaryCandidatesProvider.notifier)
                        .eraseDrafts(ids);
                    if (deleted) {
                      book.links.removeWhere((k, v) => ids.contains(k));
                      book.save();
                    }
                    message = deleted ? '已删除关联候选' : '候选正在处理或需核对保存结果，请稍后重试。';
                  } on FileSystemException {
                    message = '未完成清理，请重试。';
                  }
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(
                      ctx,
                    ).showSnackBar(SnackBar(content: Text(message)));
                  }
                },
              ),
          ],
        ),
      );
    },
  );
}

String sourceLabel(ProjectBook book, String id) {
  final m = book.moments[id];
  if (m != null && !m.excluded) return '${m.stamp} · ${m.project}';
  final time = int.tryParse(id.split('-').first);
  return '已移除或排除 ${time == null ? "" : DateTime.fromMicrosecondsSinceEpoch(time).toString().substring(0, 16)}';
}
