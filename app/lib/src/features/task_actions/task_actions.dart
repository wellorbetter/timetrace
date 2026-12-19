import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../time_tools/providers/time_tools_provider.dart';

class TaskAction extends StatelessWidget {
  const TaskAction(this.action, {super.key, this.onSaved});
  final ValueChanged<String>? onSaved;
  final String action;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.playlist_add),
    label: const Text('加入本机任务'),
    onPressed: () async {
      var text = action;
      final confirmed = await showDialog<String>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('核对本机任务'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: action,
                    maxLength: 240,
                    decoration: const InputDecoration(labelText: '任务内容'),
                    onChanged: (v) => update(() => text = v.trim()),
                  ),
                  Text(onSaved == null ? '仅写入任务清单。' : '添加后任意一端完成，另一端也会完成。删除任务只解除关联。'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: text.isEmpty
                    ? null
                    : () => Navigator.pop(context, text.trim()),
                child: const Text('确认添加'),
              ),
            ],
          ),
        ),
      );
      if (confirmed == null || !context.mounted) return;
      final container = ProviderScope.containerOf(context, listen: false);
      final tasks = container.read(timeToolsProvider.notifier);
      await tasks.ensureLoaded();
      if (!context.mounted) return;
      final state = container.read(timeToolsProvider);
      String message;
      if (!state.canEdit) {
        message = '任务清单暂不可用，未添加';
      } else if (state.data.tasks.any((task) => task.text == confirmed)) {
        message = state.dirty ? '清单中已有这条任务，请在任务清单核对保存状态' : '清单中已有这条任务';
      } else if (!tasks.addTask(confirmed)) {
        message = '未添加，请检查任务内容和清单容量';
      } else {
        final id = container.read(timeToolsProvider).data.tasks.last.id;
        await tasks.flush();
        if (!context.mounted) return;
        if (!container.read(timeToolsProvider).dirty) onSaved?.call(id);
        message = container.read(timeToolsProvider).dirty
            ? '任务暂未保存，请在任务清单重试'
            : '已加入本机任务清单';
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    },
  );
}
