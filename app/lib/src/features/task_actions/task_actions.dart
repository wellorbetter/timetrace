import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../time_tools/providers/time_tools_provider.dart';

class TaskAction extends StatelessWidget {
  const TaskAction(this.action, {super.key});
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
                  const Text('仅写入任务清单，原跟进保持不变。'),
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
        await tasks.flush();
        if (!context.mounted) return;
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
